# Agent instructions

## Repository layout

- `.github/` contains reusable GitHub Actions workflows; `templates/workflows/` contains caller-workflow examples.
- `gitlab-ci/` contains GitLab pipeline configuration.
- `docker/github/` and `docker/gitlab/` contain self-hosted runner configuration and documentation.
- `github-runner.sh`, `gitlab-runner.sh`, and `check-yaml-format.sh` are root-level helper scripts. `inc/` contains shared shell helpers.
- Before changing a component, read its nearby README and follow the existing interfaces and configuration conventions.

## Bash scripts

- Make scripts easy for a person to understand and safely edit. Add clear comments above significant command blocks explaining what they do and why, especially for commands with non-obvious, destructive, privileged, or external effects. Prefer explaining intent over narrating shell syntax.
- Build multi-option Docker invocations as Bash arrays: start with an array such as `docker_command=(docker run)` and append arguments on separate lines. Keep each option easy to disable by commenting out its own append line. Explain non-obvious options in nearby comments. Only when about 5 or more arguments are needed.
- Run command arrays with quoted array expansion, such as `"${docker_command[@]}"`. Do not assemble commands into strings or use `eval` to execute them; arrays preserve argument boundaries and handle spaces safely.
- Quote variable expansions unless word splitting or glob expansion is explicitly intended. Use functions for reusable operations and clear command dispatch/help text for scripts with subcommands.
- For new scripts, use a Bash shebang and `set -euo pipefail` where compatible. When editing an existing script, preserve its local formatting and account for its current error-handling behavior rather than making unrelated style changes.

## Changes and validation

- Keep changes focused on the affected workflow, runner, or helper script; update nearby documentation when behavior or configuration changes.
- For shell-script changes, run `bash -n` on each changed script. For YAML changes, run `./check-yaml-format.sh`.
- Prefer safe checks such as syntax validation or an existing dry-run option before executing commands that start, stop, or modify Docker containers.

## Commit Message

### Format

The Conventional Commit format is based on [ConventionalCommits.Org](https://www.conventionalcommits.org/en/v1.0.0/)
and is as follows where the blank lines are separators between description, body and footer.

```
<header>

[optional body]

[optional footer]
```

#### Full Example

Below is a full example of a commit message where the body groups changes by commit type.
When a single commit encompasses changes across multiple areas, the body can organize bullet points
under type-based subheadings (e.g., `build:`, `feat:`, `fix:`).
The `build.py version` command extracts the body as-is for release notes, so this structure
produces well-organized changelists.

```
refactor: modernize build system and improve engine

Refactor the build system to modernize CMake configuration and update dependencies.
Improve the TTS engine with better logging and synthesis fixes.

build:
- Modernize CMake configuration and presets in `CMakePresets.json`
- Make Qt version configurable via `build.ini` instead of hard-coded
- Update Piper library to v1.6.0-rc.1 with improved CMake config

feat:
- Add audio playback support to CLI test tool
- Add `SF_QT_LOGGING_RULES` env var support for Wine compatibility

fix:
- Fix synthesize method and improve logging context in engine
- Fix Doxygen typos in `TextToSpeechEngine.h`
- Fix member naming in CommandLine test class: `m` prefix to `_` prefix

refactor:
- Unify logging categories across engine and test apps
- Improve settings handling in GUI test app

docs:
- Add troubleshooting section to `README.md` with logging examples
- Document `SF_QT_LOGGING_RULES` usage for Wine compatibility

chore:
- Clean up `.gitignore` with consolidated patterns
- Update `build.ini` with Wine fixes and Qt version config

Fixes: #1420
Signed-off-by: Jane Doe <jane.doe@example.com>
```

#### Header

The **header** and the first mandatory line of the commit message has a format as:

```
<type>(<scope>)!: <short summary>
│       │      │      │
│       │      │      └─⫸ Summary in an imperative mood.
│       │      │
│       │      └─⫸ Optional exclamation mark '!' indicating a breaking change.
│       │
│       └─⫸ Commit Scope: common|compiler|config|cmake|changelog|docs-infra|pack|iface|etc...
│
└─⫸ Commit Type: build|ci|chore|docs|feat|fix|perf|refactor|style|test|revert
```

The commit message should be written in an imperative mood, which means it should describe
the action that the commit will perform, rather than the action that has been performed.
For example, "Fix bug" rather than "Fixed bug".

#### The Body (Optional)

The body provides a detailed description of the change.
The Context: You may use past tense to describe the historical problem or the old state of the codebase.
The Solution: Use the imperative mood when describing the specific actions the new code executes to resolve the issue.

#### The Footer (s) (Optional)

```
<token>: <description/value>
 │        │
 │        └─⫸ Description or a value.
 │
 └─⫸ Token without spaces.
```

The footer is reserved for tracking issues (e.g., Fixes: #123) or providing notes on changes.

```
Fixes: #1420
Signed-off-by: Jane Doe <jane.doe@example.com>
Co-authored-by: Alex Smith <alex.smith@example.com>
Co-authored-by: Bob Jones <bob.jones@example.com>
Reviewed-by: Sarah Connor <sarah.connor@example.com>
See-also: https://github.com
```

### Type of Commits

| Type     | Description                                                                                                | Version Effect                                                                |
|----------|------------------------------------------------------------------------------------------------------------|-------------------------------------------------------------------------------|
| fix      | Fixes a bug in the codebase.                                                                               | Patch version bump or unless a breaking change.                               |
| feat     | Introduces a new feature to the codebase.                                                                  | Minor version bump unless a breaking change.                                  |
| build    | Changes that affect the build process or build tools.                                                      | No direct effect, but may indirectly influence semantic versioning decisions. |
| chore    | Changes that affect the build process or maintain the project (e.g., documentation changes, tool updates). | No direct effect.                                                             |
| ci       | Changes to the continuous integration configuration.                                                       | No direct effect.                                                             |
| docs     | Changes to the project documentation.                                                                      | No direct effect.                                                             |
| style    | Changes that only affect code style or formatting.                                                         | No direct effect.                                                             |
| refactor | Changes that improve the internal structure of the code without adding new features or fixing bugs.        | No direct effect.                                                             |
| perf     | Changes that improve performance.                                                                          | No direct effect, but when gains are significant it could.                    |
| test     | Changes that add or modify tests.                                                                          | No direct effect.                                                             |
| revert   | Reverts a previous commit mentioning the concerned commit hash.                                            | No direct effect.                                                             |

> **Note:**
>
> While some types don't directly affect version numbers, they can still be valuable for understanding
> the project history and making informed decisions about semantic versioning.
> The by the standard mentioned special footer `BREAKING CHANGE:` is not honored and is replaced the
> header containing the `!` exclamation-mark to cause a major version bump.

### Examples of Message Headers

1. `feat(auth)!: Implement a new authentication system.`
   This message introduces a new feature (`feat`) that likely has backward-incompatibilities (`!`) and might require a
   major version bump.
2. `fix: Update dependency versions to address security vulnerabilities.`
   This message fixes a bug (`fix`) by updating dependencies,
   but doesn't introduce new features or breaking changes, so the version should likely remain unchanged.
3. `build(deps): Upgrade build tools to the latest version.`
   This message clarifies the scope (`build(deps)`) of changes affecting build dependencies and doesn't directly impact
   the project's functionality,
   so versioning is likely unaffected.
4. `chore: Update project documentation.`
   This message reflects maintenance changes (`chore`) to documentation and doesn't introduce new features or bugs,
   so the version likely stays the same.
5. `ci: Configure continuous integration for merge requests.`
   This message describes changes to the CI process (`ci`), which typically don't affect the project's public version,
   so the versioning remains unchanged.
6. `docs: Add a new tutorial for beginners.`
   Similar to updating project documentation (`chore`), adding a tutorial (`docs`) doesn't impact functionality and
   likely does not warrant a version change.
7. `style: Fix code formatting issues.`
   This message addresses code style (`style`), which doesn't introduce new features or fix bugs, so the version
   shouldn't change.
8. `refactor: Improve code readability and maintainability.`
   While refactoring code (`refactor`) doesn't directly introduce new features or fix bugs, significant improvements
   might influence a minor version bump, but
   it depends on project specifics.
9. `perf: Optimize performance for large datasets.`
   Similar to refactoring, performance improvements (`perf`) might warrant a minor version bump for significant
   optimizations, but the decision depends on
   project context.
10. `test(auth): Add unit tests for a new feature.`
    Adding tests (`test`) is a good practice and doesn't affect the project's functionality or introduce breaking
    changes, so the version likely remains
    unchanged.

# Code Review

### General

The result of a review is added in the `REVIEW.md`file in the designated chapter.
Each remark gets its own numbered paragraph and a link to the file (s) in question with a line numer behind it.
The remark should be written in an imperative mood, which means it should describe the action that is to be performed.
For example, "Fix bug" rather than "Fixed bug".

> **Note:** When JetBrains Junie is used in the console and issues are listed,
> create clickable links to the exact location in the file.

### Full Review

The name format of the chapter is `👀 <YYYY-MM-DDTHH:MM> General: <reviewer-name>`.

The term 'Full Review' means, all files belonging to the main repository but not its submodules.
The submodules are allowed to be viewed but not reviewed or only when there are severe issues
with it impacting the main repository.

The document has per issue 3 sections of which 2 are created by the reviewer and the 3rd is created by the author.

- 🔎 Finding or Observation (By reviewer)
- 💡 Remedy or Fix (By reviewer and optional)
- ✅ Remediation (By author)

The file `../../../.gitignore` is a guide to what is to be included in the review and what is not.

### Detail or Partial Review

The name format of the chapter is `👀 <YYYY-MM-DDTHH:MM> Detail: <reviewer-name>`.
A detail review is a review of a specific file, directory or files within the main repository.

### Review Doc Example

```markdown

# Review Remarks

---

## 👀 2026-10-14T13:08 General: My-name

### ⚠️ 1: CMake version limit

#### 🔎 Finding

Due to passing arguments for the applications in `ctest` using the command line version **4.2** or higher is required.

#### 💡 Remedy/Fix

Limit the lower CMake version in the range in file [./CMakeLists.txt](../../../doc/CMakeLists.txt)(:1) to version
**4.2**.

---

### ⚠️ 2: Formatting Checking

#### 🔎 Observation

Formatting is not according to the current company standard.

#### 💡 Remedy

Create a format check job in the GitLab-CI file [main.gitlab-ci.yml](gitlab-ci/main.gitlab-ci.yml).

Add a bash script link to [check-format.sh](cmake/lib/bin/check-format.sh) and a Git pre-commit hook.

#### ✅ Remediation

Change the formatting to match the current company standard using the `checkformat` script.

---

## 👀 2026-10-14T13:08 Detail: Your-name

### ⚠️ 1: Comment Lines

#### Observation

File [main-piper.cpp](src/tests/app/qt/cli/main-piper.cpp) is missing comments between the code-lines
explaining the code.

#### 💡 Remedy

Create comment lines of substance which is about 25% of all lines.

#### ✅ Remediation

Add comment lines to the file [main-piper.cpp](src/tests/app/qt/cli/main-piper.cpp) to match the current company
standard.
```
