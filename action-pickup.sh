#!/usr/bin/env bash

#set -euo pipefail

# Script directory and repository root
script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
script_name="$(basename "${BASH_SOURCE[0]}")"

# Include WriteLog function.
source "${script_dir}/inc/Miscellaneous.sh"
## Trap script exit with function.
trap 'ScriptExit "${BASH_SOURCE}" "${BASH_LINENO}" "${BASH_COMMAND}"' EXIT

project_name=piper1-gpl
#project_name=sf-trial-devops
container_name="runner"
#image="avolphen/amd64-gnu-cpp:24.04"
#image="nexus.scanframe.com/amd64/gnu-cpp:24.04-6.12.0"
image="nexus.scanframe.com/amd64/gnu-cpp:24.04"
workdir="/__w/${project_name}/${project_name}"
suffix="-00"

# add_mount SRC DST [OPTS]
# Appends a -v bind mount to create_cmd only if the host path SRC exists.
# Docker would otherwise silently create an empty directory for a missing path.
add_mount() {
	local src="$1"
	local dst="$2"
	local opts="${3:-}"

	if [[ -e "$src" ]]; then
		local spec="$src:$dst"
		if [[ -n "$opts" ]]; then
			spec+=":$opts"
		fi
		create_cmd+=(-v "$spec")
	else
		echo "Skipping mount, host path does not exist: $src" >&2
	fi
}

create_command() {
	# Build the docker create command as an array, one element per argument,
	# so paths and values with spaces are passed intact.
	create_cmd=(/usr/bin/docker create)
	# --name: fixed name so the container can be found again on later runs.
	create_cmd+=(--name "${container_name}")
	# --label: marker label carried over from the runner.
	create_cmd+=(--label 06ddd0)
	# --workdir: directory that job steps start in.
	create_cmd+=(--workdir "${workdir}")
	# --network host: share the host's network stack, so no custom network is needed.
	create_cmd+=(--network host)
	# --privileged: full capabilities, needed for Docker-in-Docker style builds.
	create_cmd+=(--privileged)
	# -e: environment variables the runner normally sets for job steps.
	create_cmd+=(-e "HOME=/github/home")
	create_cmd+=(-e "GITHUB_ACTIONS=true")
	create_cmd+=(-e "CI=true")
	create_cmd+=(-e "TERM=xterm")
	create_cmd+=(-e "SF_QT_VERSION=6.12.0")
	#
	ids_dir="/tmp/runner${suffix}/work/_temp"
	if [[ -d "${ids_dir}" && "$(stat "${ids_dir}" --format='%u')" != "0" && "$(stat "${ids_dir}" --format='%g')" != "0" ]]; then
		create_cmd+=(-e "CHECKOUT_WORKSPACE_OWNER=$(stat "/tmp/runner${suffix}/work/_temp" --format='%u:%g')")
	else
		echo "Missing or faulty (root owned) directory: ${ids_dir}"
		exit 1
	fi
	# Docker socket: lets commands inside the job talk to the host Docker daemon.
	add_mount /var/run/docker.sock /var/run/docker.sock
	# Job checkout and workspace.
	add_mount /tmp/runner${suffix}/work /__w
	# Runner helper binaries, mounted read-only.
	add_mount /tmp/runner-externals/externals /__e ro
	# Runner temp directory inside the workspace.
	add_mount /tmp/runner${suffix}/work/_temp /__w/_temp
	# Action cache inside the workspace.
	add_mount /tmp/runner${suffix}/work/_actions /__w/_actions
	# Cached tool versions (setup-* actions).
	add_mount /opt/hostedtoolcache /__t
	# Fake home directory for job steps.
	add_mount /tmp/runner${suffix}/work/_temp/_github_home /github/home
	# Workflow metadata files written by the runner.
	add_mount /tmp/runner${suffix}/work/_temp/_github_workflow /github/workflow
	# Call the special entrypoint setup script for GitHub workflows.
	#create_cmd+=(--entrypoint github-setup.sh)
	create_cmd+=(--entrypoint tail)
	# Add the image.
	create_cmd+=("${image}")
	# Add the arguments for 'tail'.
	create_cmd+=(-f /dev/null)
}

# Check if the container exists.
status="$(docker inspect --format '{{.State.Status}}' "${container_name}" 2>/dev/null)"
WriteLog "# Status (${project_name}): ${status}"

if [[ $# -eq 0 ]]; then
	cat <<EOD
Usage: ${script_name} <command> [<args...>]
  Re-attach to the runner job container on the host, creating it if it is missing.

  Commands:
    create        Creates the container.
    start         Starts the container.
    kill          Kill any running the container.
    remove        Delete the container.
    status        Report the status of the container.
    inspect       Get json content of the container.
    run [<args>]  Rin command with arguments. Defaults to bash.

EOD
else
	if [[ "$1" == "remove" ]]; then
		docker rm "${container_name}"

	elif [[ "$1" == "kill" ]]; then
		docker container remove -f "${container_name}"

	elif [[ "$1" == "inspect" ]]; then

		if [[ "${status}" != "" ]]; then
			docker inspect "${container_name}"
		fi

	elif [[ "$1" == "status" ]]; then

		if [[ "${status}" != "created" ]]; then
			docker ps --filter name="^${container_name}$"
		fi

	elif [[ "$1" == "create" ]]; then

		if [[ "${status}" != "" ]]; then
			WriteLog "# Container already created."
		else
			WriteLog "# Creating container: ${container_name}"
			create_command
			WriteLog "# Creation arguments: ${create_cmd[*]}"
			if "${create_cmd[@]}"; then
				WriteLog "# Container created."
			else
				WriteLog "# Container creation failed!"
			fi
		fi

	elif [[ "$1" == "start" ]]; then
		if docker start "${container_name}"; then
			WriteLog "# Container started...."
			sleep 5
			docker inspect --format 'exit={{.State.ExitCode}} error={{.State.Error}}' "${container_name}"
			docker logs "${container_name}"
		fi

	elif [[ "$1" == "run" ]]; then
		shift 1
		WriteLog "# Executing in container:" "$@"
		if [[ $# -eq 0 ]]; then
			exec docker exec -it -w "${workdir}" "${container_name}" bash
		else
			exec docker exec -w "${workdir}" "${container_name}" "$@"
		fi
	fi
fi
