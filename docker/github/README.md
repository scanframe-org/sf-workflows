# Self-Hosted GitHub Actions Runner

`github-runner.sh` manages the GitHub Actions runner directly with Docker CLI commands. It uses the host Docker daemon through `/var/run/docker.sock` so workflow jobs can run Docker-based actions and container jobs.

## Prerequisites

- Docker Engine installed and available to the user running the script.
- A GitHub organization and a fine-grained personal access token (PAT) with organization permission **Self-hosted runners: Read and write**.
- For workflow jobs using `container:`, the host path `/actions-runner/externals` must be populated independently; see [Container jobs](#container-jobs).

## Credentials

Create `docker/github/config/.credentials` and restrict access to it:

```bash
mkdir -p docker/github/config
chmod 700 docker/github/config
touch docker/github/config/.credentials
chmod 600 docker/github/config/.credentials
```

Add the following shell assignments to that file, replacing the placeholders locally:

```bash
GITHUB_ORG="<your-organization>"
GITHUB_PAT="<your-fine-grained-personal-access-token>"
GITHUB_RUNNER_NAME="sf-build"
```

The credential file is ignored by Git. Never commit it, print its contents, or include token values in logs or support requests. The runner uses the PAT to obtain registration tokens; if the PAT expires or loses permission, update the local file.

## Running and managing the runner

Run the runner in the foreground:

```bash
bash github-runner.sh run
```

Start it in the background and use the other lifecycle commands as needed:

```bash
bash github-runner.sh start
bash github-runner.sh status
bash github-runner.sh log
bash github-runner.sh exec -- /bin/bash
bash github-runner.sh stop
```

The runner is organization-scoped and uses the `sf-build` label. To run multiple instances, pass a suffix; it is applied to the container and runner names and to both sides of the workspace mount:

```bash
bash github-runner.sh --suffix=-01 start
bash github-runner.sh --suffix=-01 status
bash github-runner.sh --suffix=-01 log -- --tail 100
bash github-runner.sh --suffix=-01 stop
```

The corresponding workspace is `/tmp/runner-01`, with `RUNNER_WORKDIR` and `RUNNER_HOOK_WORK_ROOT` set to `/tmp/runner-01/work`. The job-start hook uses `RUNNER_HOOK_WORK_ROOT` because `RUNNER_WORKDIR` is not available in the hook environment. Keep the host and container workspace paths identical so the host Docker daemon can mount job workspaces correctly. Use `--dry-run` to preview lifecycle actions and `--debug` for safe action logging; neither prints credential values. Run `bash github-runner.sh --help` for the complete CLI.

## Registration token helper

The runner image retrieves registration tokens automatically. If you need a token manually, the retained helper supports reading `GITHUB_ORG` and `GITHUB_PAT` from the credentials file:

```bash
bash inc/github-runner/get-access-token.sh --
```

It also supports explicit organization and PAT arguments. The helper prints GitHub's registration-token response to standard output; treat that output as a secret and do not capture it in shared logs.

## Container jobs

The runner bind-mounts `/actions-runner/externals` at the same path in its container. The host Docker daemon resolves this path on the host when it starts workflow job containers, so the host directory must contain the runner externals (including the required Node runtimes) from a compatible runner image. The launcher does not provision this host path; arrange and refresh it independently, especially when changing the runner image version. If it is missing or out of date, container jobs can fail to start their actions.

The runner also uses host networking, privileged mode, and the Docker socket. Only use it for repositories and workflows you trust.

## Workspace cleanup

Before each job, `docker/github/job-started.sh` clears the job workspace to prevent files from previous jobs affecting a later run. It is mounted read-only into the runner container.
