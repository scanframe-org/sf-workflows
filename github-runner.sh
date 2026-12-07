#!/usr/bin/env bash
#
# github-runner.sh - Manage a local Docker container mirroring GitHub Actions runner runtime
#
set -euo pipefail

: "${TERM:=dumb}"
: "${CI:=}"

# Script directory and repository root
script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
script_name="$(basename "${BASH_SOURCE[0]}")"
zip_name="runner-externals.zip"

# Hack to get this script top create a zip file when this script replaces the entrypoint.
if [[ -f /.dockerenv ]]; then
	if cd /actions-runner && [[ -d externals ]]; then
		echo "Zipping..."
		zip -qr "/export/${zip_name}" externals
		ls -la "/export/${zip_name}"
		exit 0
	fi
	exit 1
fi

# Include WriteLog function.
source "${script_dir}/inc/Miscellaneous.sh"
## Trap script exit with function.
trap 'ScriptExit "${BASH_SOURCE}" "${BASH_LINENO}" "${BASH_COMMAND}"' EXIT

# Load runner settings and credentials.
credentials_file="${script_dir}/docker/github/config/.credentials"
if [[ -f "${credentials_file}" ]]; then
	# shellcheck disable=SC1090
	source "${credentials_file}"
fi

flag_debug=false
flag_dry_run=false
zip_dir="/tmp"
runner_name="${GITHUB_RUNNER_NAME:-github-runner}"
#registry_image="myoung34/github-runner:latest"
registry_image="avolphen/amd64-github-runner:latest"
runner_suffix=""
container_name=""
runner_workdir=""
mount_dir="/tmp/runner-externals"

function set_container_suffix {
	runner_suffix="${1}"
	container_name="${runner_name}${runner_suffix}"
	runner_workdir="/tmp/runner${runner_suffix}"
}

function ensure_container_does_not_exist {
	if docker container inspect "${container_name}" >/dev/null 2>&1; then
		WriteLog ": Container '${container_name}' already exists; stop/remove it before creating another." >&2
		exit 1
	fi
}

set_container_suffix "-00"

# Prints help information
show_help() {
	local cmd_name
	cmd_name="$(basename "${0}")"
	cat <<EOF
Usage: ${cmd_name} [<options>] <command> [-- <args...>]
  Manage and run a local Docker container mirroring GitHub Actions workflow job environment.

  Options:
    -h, --help    Show this help message.
    -d, --dry-run Show Docker actions without executing them.
    -D, --debug   Log Docker actions without exposing credentials.
    -s, --suffix  Suffix for the name of the runner.

  Commands:
    pull          Pull the image from the private registry.
    run           Start the Docker runner container in the foreground (attached).
    start         Start the Docker runner container in the background (detached).
    stop          Stop and remove the running background container.
    status        Show the status of the runner container.
    log           Show the log of the runner container.
    exec          Execute a command or interactive shell inside the container.
                  All arguments after '--' are passed directly to the container.
    attach        Open a Bash shell in the runner container.
    zip-file      Creates a zip-file in directory '${zip_dir}' when it does not exist yet.
    zip-mount     Fuse mount the externals directory.
    zip-umount    Fuse unmount the externals directory.

  Combi-commands:
    do-run        Executes zip-file, zip-mount and finally run in a loop.
    do-start      Executes zip-file, zip-mount and start for background operation.
    do-status     Executes status command in a loop.
EOF
}

if [[ $# -eq 0 ]]; then
	show_help
	exit 0
fi

# Parse options.
if ! temp=$(getopt -o 'hdDs:' --long 'help,dry-run,debug,suffix:' -n "$(basename "${0}")" -- "$@"); then
	show_help
	exit 1
fi
eval set -- "$temp"
unset temp
while true; do
	case "${1}" in
	-h | --help)
		show_help
		exit 0
		;;

	-d | --dry-run)
		flag_dry_run=true
		shift
		continue
		;;

	-D | --debug)
		flag_debug=true
		shift
		continue
		;;

	-s | --suffix)
		set_container_suffix "${2}"
		shift 2
		continue
		;;

	'--')
		shift
		break
		;;

	*)
		WriteLog "! Internal error on argument: ${1}" >&2
		exit 1
		;;
	esac
done

# Get the command which is the first positional argument.
cmd=""
if [[ $# -gt 0 ]]; then
	cmd="$1"
	shift
fi

# Parse options
exec_args=()
# If arguments remain after command.
if [[ $# -gt 0 ]]; then
	if [[ "${1}" == "--" ]]; then
		shift
		exec_args+=("${@}")
	else
		exec_args+=("${@}")
	fi
fi

# Function to check if container is running.
is_container_running() {
	[[ "$(docker container inspect --format '{{.State.Running}}' "${container_name}" 2>/dev/null)" == "true" ]]
	#	local cid
	#	cid="$(docker ps -q --filter "name=^/${container_name}$")"
	#	[[ -n "${cid}" ]]
}

# Function to check if container exists (running or stopped).
container_exists() {
	local cid
	cid="$(docker ps -a -q --filter "name=^/${container_name}$")"
	[[ -n "${cid}" ]]
}

# Function to remove container if it exists
remove_container_if_exists() {
	if container_exists; then
		docker rm -f "${container_name}"
	fi
}

function do_command {
	cmd="$1"
	shift 1
	case "${cmd}" in

	pull)
		docker image pull "${registry_image}"
		;;

	run | start)
		if is_container_running; then
			WriteLog "# Container '${container_name}' is already running."
			return 1
		fi
		docker_command=(docker run)
		docker_command+=(--name "${container_name}")
		docker_command+=(--network host)
		docker_command+=(--privileged)
		docker_command+=(--security-opt "label:disable")
		#docker_command+=(--env "CONFIGURED_ACTIONS_RUNNER_FILES_DIR=${runner_workdir}/data")
		docker_command+=(--env "DISABLE_AUTOMATIC_DEREGISTRATION=true")
		# Enable debugging on container.
		docker_command+=(--env "DEBUG_OUTPUT=${flag_debug}")
		# Enable debugging on the action runner.
		docker_command+=(--env "ACTIONS_RUNNER_DEBUG=${flag_debug}")
		docker_command+=(--env "EPHEMERAL=true")
		docker_command+=(--env "UNSET_CONFIG_VARS=true")
		docker_command+=(--env "DISABLE_AUTO_UPDATE=true")
		docker_command+=(--env "RUN_AS_ROOT=false")
		docker_command+=(--env "ACCESS_TOKEN=${GITHUB_PAT}")
		docker_command+=(--env "RUNNER_SCOPE=org")
		docker_command+=(--env "ORG_NAME=${GITHUB_ORG}")
		docker_command+=(--env "RUNNER_NAME=${container_name}")
		docker_command+=(--env "RUNNER_WORKDIR=${runner_workdir}/work")
		docker_command+=(--env "LABELS=sf-build")
		docker_command+=(--env "ACTIONS_RUNNER_HOOK_JOB_STARTED=/opt/runner-hooks/job-started.sh")
		docker_command+=(--volume "/var/run/docker.sock:/var/run/docker.sock")
		docker_command+=(--volume "${runner_workdir}:${runner_workdir}")
		docker_command+=(--volume "${script_dir}/docker/github/job-started.sh:/opt/runner-hooks/job-started.sh:ro")
		docker_command+=(--volume "/actions-runner/externals:/actions-runner/externals")
		externals_host_path=""
		# Check if the externals is mounted.
		if mountpoint -q "${mount_dir}"; then
			externals_host_path="${mount_dir}/externals"
			WriteLog "# Using externals mounted at: ${externals_host_path}"
			docker_command+=(--volume "${externals_host_path}:${externals_host_path}")
		# Check if the mount directory is empty.
		elif [[ -n "$(ls -A "${mount_dir}/externals" 2>/dev/null)" ]]; then
			externals_host_path="${mount_dir}/externals"
			WriteLog "# Using externals at: ${externals_host_path}"
			docker_command+=(--volume "${mount_dir}:${mount_dir}")
		# Check if the original directory exists.
		elif [[ -d "/actions-runner/externals" ]]; then
			externals_host_path="/actions-runner/externals"
			WriteLog "# Using externals at: ${externals_host_path}"
			docker_command+=(--volume "${externals_host_path}:${externals_host_path}")
		# Report and suggest.
		else
			WriteLog "! Missing directory: zip mount directory '${mount_dir}' or original '/actions-runner/externals'!"
			WriteLog ": Consider mounting the '${zip_name}' using command: $0 zip-mount"
			return 1
		fi
		docker_command+=(--env "RUNNER_EXTERNALS_HOST_PATH=${externals_host_path}")
		WriteLog "# RUNNER_EXTERNALS_HOST_PATH passed to runner: ${externals_host_path}"
		# Run the container.
		if [[ "${cmd}" == "run" ]]; then
			WriteLog "# Starting GitHub Actions runner container '${container_name}' in the foreground."
			ensure_container_does_not_exist
			docker_command+=(--rm)
			docker_command+=(--interactive)
			docker_command+=(--tty)
			if ${flag_dry_run}; then
				for entry in "${docker_command[@]}"; do
					if [[ "${entry}" =~ ^ACCESS_TOKEN=.* ]]; then
						entry="${entry%"${BASH_REMATCH[0]}"}ACCESS_TOKEN=***REDACTED***"
					fi
					WriteLog "- ${entry}"
				done
			else
				"${docker_command[@]}" "${registry_image}" "$@"
			fi
		# Start the container.
		else
				WriteLog "# Starting GitHub Actions runner container '${container_name}' in the background."
  			if docker container inspect "${container_name}" >/dev/null 2>&1; then
				if is_container_running; then
					WriteLog "# Container %s is already running: ${container_name}" >&2
					return 1
				fi
				docker container start "${container_name}"
			else
				#docker_command+=(--rm)
				docker_command+=(--detach)
				docker_command+=(--restart unless-stopped)
				"${docker_command[@]}" "${registry_image}" "$@"
			fi
		fi
		return $?
		;;

	stop)
		if is_container_running; then
			WriteLog "# Stopping GitHub Actions runner container '${container_name}'."
			docker stop "${container_name}"
			docker rm "${container_name}"
			WriteLog "# Container '${container_name}' stopped."
		elif container_exists; then
			WriteLog "# Removing stopped container '${container_name}'."
			docker rm "${container_name}"
			WriteLog "# Container '${container_name}' removed."
		else
			WriteLog "# Container '${container_name}' is not running."
		fi
		;;

	status)
		if is_container_running; then
			WriteLog "# Container '${container_name}' is RUNNING."
			docker ps --filter "name=^/${container_name}$"
		elif container_exists; then
			WriteLog "# Container '${container_name}' is STOPPED."
			docker ps -a --filter "name=^/${container_name}$"
		else
			WriteLog "# Container '${container_name}' is NOT created."
		fi
		;;

	log)
		if ! is_container_running; then
			WriteLog "# Container '${container_name}' is not running."
			return 1
		fi
		docker logs -f "${exec_args[@]}" "${container_name}"
		return $?
		;;

	remove)
		if ! container_exists; then
			WriteLog "# Container '${container_name}' does not exist."
			return 1
		fi
		docker rm -f "${container_name}"
		return $?
		;;

	exec)
		if ! is_container_running; then
			WriteLog "# Container '${container_name}' is not running."
			return 1
		fi
		docker exec "${container_name}" bash -c "${*}"
		;;

	attach)
		if ! is_container_running; then
			WriteLog "# Container '${container_name}' is not running."
			return 1
		fi
		docker exec --interactive --tty "${container_name}" bash
		return $?
		;;

	zip-file)
		# Create a zip file from the containers '/actions-runner/externals' directory in the designated directory.
		# Check if the file already exists.
		if [[ -f "${zip_dir}/${zip_name}" ]]; then
			WriteLog "# Zip file already exists at: ${zip_dir}/${zip_name}"
		else
			docker_command=(docker run)
			docker_command+=(--network host)
			docker_command+=(--rm)
			docker_command+=(--hostname exporter)
			docker_command+=(--user "$(id -u):$(id -g)")
			docker_command+=(--volume "${zip_dir}:/export")
			# Override the entrypoint script.
			docker_command+=(--volume "${script_dir}/${script_name}:/entrypoint.sh")
			docker_command+=(--workdir "/actions-runner")
			docker_command+=("${registry_image}")
			if ! "${docker_command[@]}"; then
				WriteLog"! Zipping failed of: /actions-runner/externals"
				return 1
			fi
		fi
		;;

	zip-mount)
		if ! command -v fuse-zip; then
			WriteLog "! Missing command: fuse-zip"
		fi
		if mountpoint -q "${mount_dir}"; then
			WriteLog "# Already mounted: ${mount_dir}"
		elif [[ ! -f "${zip_dir}/${zip_name}" ]]; then
			WriteLog "! Missing file: ${zip_dir}/${zip_name}"
			WriteLog ": Run first: ./${script_name} zip-file"
		else
			WriteLog "# Mounting: ${mount_dir}"
			mkdir --parents "${mount_dir}"
			fuse-zip "${zip_dir}/${zip_name}" "${mount_dir}" -o nonempty,rw,allow_other
		fi
		;;

	zip-umount)
		if ! mountpoint -q "${mount_dir}"; then
			WriteLog ": Is NOT mounted: ${mount_dir}"
		else
			WriteLog "# Unmounting: ${mount_dir}"
			fusermount -u "${mount_dir}"
		fi
		;;

	*)
		WriteLog "! Error: Unknown command '${cmd}'"
		show_help
		return 1
		;;
	esac
}

case "${cmd}" in

do-run)
	do_command zip-file
	do_command zip-mount
	while do_command run; do
		WriteLog "# Re-running..."
	done
	;;

do-start)
	do_command zip-file
	do_command zip-mount
	do_command start
	;;

do-status)
	while sleep 1; do
		do_command status
	done
	;;

*)
	do_command "${cmd}" "${@}"
	;;

esac
