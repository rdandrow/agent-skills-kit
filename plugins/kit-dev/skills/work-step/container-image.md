# Changing a container image

Read this from `work-step` step 4 when the item changes what goes into a container
image the project builds, or how it's built, tagged, or pushed: a Dockerfile or
Containerfile, a file or package added to an image, a build argument, a base image.
The profile's **Run → Images** names the images, how they're built, the test that runs
inside a built image, the platforms, and the registry. Section 1 is for every image;
section 2 adds what a program that builds images of other projects needs (a sandbox,
an image per task or per project).

Pin each base image by tag and digest (`FROM python:3.13-slim@sha256:<digest>`).
Dependabot's `docker` ecosystem, set in `.github/dependabot.yml` for the Dockerfile's
directory, updates both (checked in Dependabot's source); its `github-actions` one
doesn't. With nothing bumping the pin, record it under the profile's **Dependencies →
Held packages**, as `kit-ci:ci-github-actions` says for service images (if it's
enabled).

## 1. Any image the project builds

- **No secret in an image**: not in a layer, a build argument, a label, or the build's
  metadata. A build argument a `RUN` step uses shows in `docker history`. A
  credential the build needs is a build secret (`RUN --mount=type=secret`), which
  neither the history nor the image keeps (both checked on Docker 29.10).
- **Files the running program must not change** (its settings, a policy, a binary it
  trusts): owned by root (`--chown=0:0`), with the mode stated (`--chmod`). **Make the
  directory first, with its own mode:** a `COPY --chmod=0644` that creates the parent
  directory gives the directory 0644 too, with no search permission, so only root can
  read the file (checked on Docker 29.10 with BuildKit). In one repo a program run as
  an ordinary user then skipped the settings file it couldn't read, and carried on
  with none.
- **Copy those files in after every step that runs as root**: setup commands and the
  install scripts of every dependency. In one repo they went in first, and a setup
  command that deleted one gave an image that built without a word and dropped the
  restriction the file held.
- **A setting the program must keep** goes in a file it reads and the user can't
  change, not in `ENV`: a shell in the container can unset a variable.
- **Test inside the built image, as the user it runs as** (`docker run --user
  <uid>:<gid>`), not as root: root passes checks the real user fails. Read what the
  program actually loaded (its own report of settings or plugins), not only that the
  file exists. For each thing the image must refuse (an update, a write to a protected
  file), the test tries it. The same trap in any test is "Permissions and guardrails
  checked as root" in `kit-testing:review-tests`' `quick-checklist.md` (if it's
  enabled: load it only to open that file at its base directory with Read).
- **What's built once per platform can differ per platform.** Read a fact you record
  (a version, a digest) from each platform's image, not the first. Build every
  platform the profile names once by hand before the PR: a test usually builds only
  the machine's own.
- **Break each rule and watch its test fail** (step 5). An image test takes minutes:
  run the mutations as one background batch, each restored from its own backup before
  the next (`kit-testing:review-tests`' `mutation.md`, if it's enabled: load it only to
  open that file at its base directory with Read, not by searching), and don't edit
  the image's files while it runs.

## 2. A program that builds images of other projects

- **The Dockerfiles are fixed files.** A value from the project being built (a
  setting, a package list, a command) reaches the build as a build argument or inside
  a file copied into the build context, never pasted into Dockerfile text.
- **Check a value before passing it to `docker` or `git` as an argument:** one that
  starts with `-` is read as an option, so refuse it, and put `--` before a URL or a
  path where the command takes one (`git clone -- <url> <dir>`). Make a path the user gave absolute first: the commands run in the build's
  temporary context, not the user's directory.
- **Build from a commit, not a working directory.** In one repo copying the project's
  directory brought in ignored files holding secrets, let the project's own
  `.dockerignore` decide what was copied, and recorded a commit that didn't describe
  the image. Clone the checked-out commit into the build context instead.
- **Run a command in such an image with `--entrypoint`**: otherwise the base image's
  own entrypoint gets the words as its arguments.
- **A tag of its own for each image you'll refer to by digest.** When a later build
  moves the tag, the earlier image is gone, by `<name>@<digest>` and by id (checked on
  Docker 29.10 with the containerd image store), so a recorded digest stops resolving.
- **Try a change to naming, tags, or pushing against a registry on the loopback
  address** (`docker run -d -p 127.0.0.1:<port>:5000 registry:2`), pull it back by
  digest, then remove the registry.
- **Remove what a trial left:** the images and tags it made, containers still running,
  and any registry or network it started. Only what you started (`kit-dev:run-locally`
  step 5's rule).
