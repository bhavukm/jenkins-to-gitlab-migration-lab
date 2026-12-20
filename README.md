# Jenkins to GitLab CI/CD Migration: Python on EC2 (No App Containers)

A beginner-friendly, production-inspired hands-on lab that migrates a Jenkins pipeline to GitLab CI/CD while keeping the Python application deployed directly on an Amazon EC2 instance.

> **Important distinction:** Jenkins runs in a Docker container in this local lab. The Python application does **not** run in a Docker container. It runs on the EC2 host as a normal Python/Gunicorn process managed by `systemd`. GitLab Runner uses a temporary Python job image for CI work; that does not containerize the deployed application.

## 1. What are we migrating?

We are changing the system that runs the automation, not changing where the application runs.

### Before: Jenkins

1. A developer pushes Python code to the Git repository.
2. Jenkins detects the change or is started manually.
3. Jenkins reads the `Jenkinsfile`.
4. Jenkins runs validation, tests and packaging.
5. Jenkins copies the release package to the application EC2 instance over SSH.
6. The EC2 host installs the release and restarts the Python service.

### After: GitLab CI/CD

1. A developer pushes Python code to GitLab.
2. GitLab creates a pipeline using `.gitlab-ci.yml`.
3. A GitLab Runner executes the jobs.
4. The pipeline validates, tests and packages the same application.
5. An approved deployment job copies the release package to the same application EC2 instance over SSH.
6. The EC2 host installs the release and restarts the same Python service.

The application code, runtime, EC2 host, service port and deployment outcome stay the same. Jenkins' pipeline definition and execution infrastructure are replaced by GitLab's pipeline definition and runners.

**Lab assumption:** the example uses a separate application EC2 target. Jenkins runs in a local Docker container on the recording machine, not on the target EC2. This keeps the lab inexpensive and makes the distinction between CI infrastructure and the application host visible. If the existing company design runs Jenkins and applications on the same EC2 instance, the same pipeline translation concepts apply, but review that co-location as a separate security and availability concern rather than reproducing it as the recommended target design.

## 2. Why organisations move from Jenkins to GitLab CI/CD

Jenkins is a capable and widely used automation server. The reason to migrate is usually platform simplification and standardisation, not because Jenkins cannot deploy the application.

| Reason | Plain-English explanation |
|---|---|
| Source code and CI/CD in one platform | If the organisation already stores code in GitLab, the pipeline can live in the same project instead of being managed in a separate Jenkins server. |
| Less separate infrastructure | A migrated pipeline may no longer need its own Jenkins controller, its backup/upgrade process or a separate plugin-maintenance process. GitLab Runner capacity still has to be provided and maintained where self-managed runners are used. |
| Pipeline as code | `.gitlab-ci.yml` is committed with the application. A reviewer can see who changed the pipeline, what changed and which commit introduced it. |
| Merge request visibility | Developers can review pipeline results alongside merge requests and source-code changes. |
| Shared standards | Teams can reuse GitLab CI/CD templates, variables and common job patterns instead of maintaining separate Jenkins jobs for every repository. |
| Integrated capabilities | GitLab has native concepts for artifacts, environments, variables, approvals and security scanning. Exact features and availability depend on GitLab version and subscription tier. |
| Flexible execution | Jobs can run on GitLab-hosted runners or on self-managed runners in the organisation's own infrastructure. |

### Reasons not to treat this as a one-click migration

- A Jenkins plugin may not have an exact GitLab equivalent.
- Jenkins shared libraries may contain important business logic that must be redesigned or moved into scripts/templates.
- Credentials, approvals, schedules, webhooks, notifications, retention rules and deployment permissions need an explicit mapping.
- GitLab runners need suitable capacity and network access to the deployment target.
- GitLab does not automatically make the pipeline cheaper or more secure. Those outcomes depend on runner design, permissions, secrets handling and operational practices.


### Optional migration accelerators

GitLab documentation also describes an AI-assisted **Convert to GitLab CI/CD** flow that can inspect a Jenkins pipeline, generate GitLab CI/CD YAML and propose the result in a merge request. Availability depends on the GitLab version, GitLab Duo Agent Platform configuration and project permissions. Treat any generated pipeline as a first draft: review secrets, runner assumptions, branch conditions, artifacts and deployment commands, then validate and test it before cutover.

GitLab also has a Jenkins integration that can trigger a Jenkins build when code is pushed to GitLab. That is useful for an interim transition, but Jenkins still executes the pipeline. A full migration moves the job logic into `.gitlab-ci.yml` and uses GitLab Runner to execute the jobs.

## 3. Jenkins and GitLab concepts: beginner comparison

| Jenkins term | GitLab equivalent | What it means |
|---|---|---|
| `Jenkinsfile` | `.gitlab-ci.yml` | The file that describes the pipeline. Jenkins uses Groovy syntax; GitLab uses YAML syntax. |
| Jenkins controller | GitLab platform | The service where pipeline definitions and execution coordination are managed. GitLab is also the repository platform in this example. |
| Jenkins agent/node | GitLab Runner | The worker that actually executes pipeline commands. |
| `agent` | Runner selection and `image` | The runner executes the job; `image` selects the job's container image when using a Docker executor. |
| `stages` | `stages` | Named groups of pipeline work, such as test and deploy. |
| `steps { sh ... }` | `script:` | The shell commands that run in a job. |
| `environment {}` | `variables:` | Environment variables available to commands. |
| Jenkins credentials | GitLab CI/CD variables or external secrets | Securely provide credentials to jobs. Do not hardcode credentials in pipeline YAML. |
| `archiveArtifacts` | `artifacts:` | Save files produced by a job so later jobs or users can retrieve them. |
| `when { ... }` | `rules:` | Decide whether a job should be included in a pipeline. |
| Jenkins `input` | `when: manual` / deployment controls | Pause for a human decision before proceeding. The exact approval model depends on GitLab tier and project configuration. |
| Jenkins plugins | GitLab native features, templates, integrations or scripts | Check each plugin individually; do not assume exact feature parity. |

A useful way to explain this in the video: **Jenkins reads a Groovy file and gives commands to an agent. GitLab reads a YAML file and gives commands to a Runner.** The application commands can remain almost identical even though the pipeline syntax changes.

## 4. Lab architecture and the five pipeline steps

```text
Developer
   |
   v
GitLab repository
   |  .gitlab-ci.yml
   v
GitLab Runner (Docker executor)
   |
   +--> 1. Validate Python syntax
   +--> 2. Install dependencies and run unit tests
   +--> 3. Create a versioned tar.gz release + SHA-256 checksum
   +--> 4. Manual deployment approval, then transfer release over SSH
   +--> 5. Run a remote health check over SSH
   |
   v
Application EC2 instance
   |
   +--> /opt/python-demo/releases/<release-id>
   +--> /opt/python-demo/current -> active release
   +--> systemd service: python-demo
   +--> Gunicorn listens on TCP/8000
```

### What is the role of Docker here?

- **Jenkins Docker container:** packages the Jenkins server for a repeatable local demonstration.
- **GitLab job container:** a temporary, isolated environment with Python and the tools needed by one CI job.
- **Application runtime:** remains a normal Python application on EC2. It is not built into an application image and is not deployed to a container platform.

The GitLab pipeline uses the Docker executor so each job can use a predictable job image. Docker-in-Docker and privileged mode are not required for this lab because we are not building or running application containers.

## 5. Repository layout

```text
jenkins-to-gitlab-migration-lab/
├── .gitlab-ci.yml                 # GitLab pipeline (destination)
├── Jenkinsfile                    # Jenkins pipeline (starting point)
├── app.py                         # Small Flask application
├── requirements.txt               # Pinned Python dependencies
├── tests/
│   └── test_app.py                # Two unit tests
├── scripts/
│   ├── deploy-via-ssh.sh           # Shared Jenkins/GitLab deploy helper
│   └── smoke-test-via-ssh.sh       # Shared remote health-check helper
├── infra/
│   └── ec2-user-data.sh            # Amazon Linux 2023 EC2 bootstrap
├── Dockerfile.jenkins              # Local Jenkins demo image
├── docker-compose.yml              # Starts Jenkins locally
└── README.md
```

The key teaching point is that both pipeline files call the same application scripts. The deployment implementation does not need to be rewritten just because the CI/CD engine changes.

## 6. Prerequisites

### Local machine

- Docker Engine and Docker Compose plugin.
- Git.
- A GitLab project where you can push the lab repository.
- An SSH client and `ssh-keygen`.

### AWS

- An Amazon Linux 2023 EC2 instance for the application.
- A security group that permits SSH from the actual CI runner/Jenkins source network. Do not open SSH (TCP/22) to `0.0.0.0/0`.
- A deployment user named `ci-deploy`, created by the EC2 bootstrap script.
- A dedicated SSH key pair for this automation. Do not reuse a personal key.
- Port 8000 is only needed from your own IP if you want to open the sample app in a browser. The pipeline health check runs over SSH against `127.0.0.1`, so it does not need public access to port 8000.

### GitLab

- A GitLab project containing this repository.
- A working runner assigned to the project or available to it.
- For this example, a Docker executor is preferred. The job image is declared in `.gitlab-ci.yml`.
- The runner must be able to reach the EC2 host on TCP/22. If the EC2 instance is private, run a self-managed runner in the same VPC or in a network with approved private connectivity. Do not expose a private instance to the public internet just to make a hosted runner reach it.

**Runner note:** GitLab-hosted runners may be convenient for public-reachability demos. For private EC2 deployment, a self-managed runner inside the VPC is the more realistic design. The example has no runner tags; if your self-managed runner requires tags, add its tag to the deploy and verify jobs (or to all jobs if all jobs must run there).

## 7. Prepare the EC2 application host

This lab targets **Amazon Linux 2023**. The user-data script installs Python 3.12, creates the application and deployment users, writes the systemd unit and installs a root-owned deployment script. Amazon Linux 2023 keeps `/usr/bin/python3` on its OS-managed Python 3.9, so the script uses the namespaced `python3.12` command and does not repoint the system symlink. The GitLab job image is also Python 3.12 so test and runtime major/minor versions align. The example pins Flask 3.1.3 and Gunicorn 27.0.1; verify and update dependency versions under your organisation's vulnerability and compatibility policy before production use.

1. Launch an Amazon Linux 2023 EC2 instance in a test VPC/subnet.
2. Configure the security group. Permit TCP/22 only from the Jenkins host or GitLab Runner network that will deploy to the instance. For a browser demo, optionally permit TCP/8000 from your own public IP only.
3. In the EC2 launch wizard, paste the contents of `infra/ec2-user-data.sh` into **Advanced details → User data**.
4. Launch the instance and wait for first-boot cloud-init to finish. Check `/var/log/cloud-init-output.log` if bootstrap fails.
5. Generate a dedicated key pair on a trusted workstation:

   ```bash
   ssh-keygen -t ed25519 -C "ci-deploy-python-demo" -f ./ci-deploy-python-demo -N ""
   ```

   This creates `ci-deploy-python-demo` (private key) and `ci-deploy-python-demo.pub` (public key). Protect the private key. This no-passphrase key is a simple CI lab credential; for a production environment, prefer short-lived identity-based access where possible, and apply rotation and restrictions.

6. Add the **public** key to the deployment user's `authorized_keys`. Connect to the EC2 instance using your normal administrative access, then run:

   ```bash
   sudo install -d -o ci-deploy -g ci-deploy -m 700 /home/ci-deploy/.ssh
   sudo sh -c 'cat >> /home/ci-deploy/.ssh/authorized_keys' <<'EOF'
   PASTE_THE_CONTENTS_OF_ci-deploy-python-demo.pub_HERE
   EOF
   sudo chown ci-deploy:ci-deploy /home/ci-deploy/.ssh/authorized_keys
   sudo chmod 600 /home/ci-deploy/.ssh/authorized_keys
   ```

7. Confirm the EC2 bootstrap installed the restricted deployment command:

   ```bash
   sudo test -x /usr/local/sbin/deploy-python-demo
   sudo visudo -cf /etc/sudoers.d/python-demo-deploy
   ```

   The `ci-deploy` user can invoke only the root-owned deployment script through sudo. It is not given unrestricted passwordless sudo.

8. Capture the EC2 SSH host key from a **trusted network** and verify its fingerprint against the instance or another trusted source. For example:

   ```bash
   ssh-keyscan -H EC2_PUBLIC_DNS_OR_IP > ec2-known-hosts
   ssh-keygen -lf ec2-known-hosts
   ```

   Do not run `ssh-keyscan` inside the CI job as a shortcut. The trusted host key should be stored before deployment and checked during each connection to reduce man-in-the-middle risk.

9. Test SSH from the machine/network that will execute Jenkins or the GitLab deploy job:

   ```bash
   ssh -i ./ci-deploy-python-demo \
     -o UserKnownHostsFile=./ec2-known-hosts \
     -o StrictHostKeyChecking=yes \
     ci-deploy@EC2_PUBLIC_DNS_OR_IP
   ```

   If the connection succeeds, exit the shell. The CI helper uses the same host-key verification approach.

### What the EC2 deployment script does

The root-owned script on EC2:

1. Validates the release identifier and expected archive path.
2. Checks the SHA-256 checksum of the uploaded archive.
3. Extracts the package into a new release directory under `/opt/python-demo/releases/`.
4. Creates a Python virtual environment and installs the pinned requirements.
5. Writes the release ID to `release.env`.
6. Moves the `current` symlink to the new release.
7. Restarts the `python-demo` systemd service.
8. Checks the local `/health` endpoint.
9. If the health check does not become healthy, it attempts to switch the symlink back to the previous release.

This is still a teaching example. A production deployment should additionally consider artifact signing, retention/cleanup of old releases, dependency provenance, secrets required by the application, log/metrics integration, capacity and rollback verification.

## 8. Run Jenkins locally first

This is the **source pipeline**. The goal is to demonstrate that the existing Jenkins workflow can deploy the Python app before translating it to GitLab.

1. Push the repository to GitLab (or another Git server Jenkins can access). Keep `Jenkinsfile` at the repository root.
2. From the repository directory, start the Jenkins container:

   ```bash
   docker compose up -d --build
   ```

3. Retrieve the initial administrator password:

   ```bash
   docker compose exec jenkins cat /var/jenkins_home/secrets/initialAdminPassword
   ```

4. Open `http://localhost:8080`, complete the initial setup and create the administrator account.
5. The Dockerfile installs the Pipeline, Git, Credentials Binding and SSH Credentials plugins. Confirm they are available under **Manage Jenkins → Plugins**.
6. Create the following Jenkins credentials under **Manage Jenkins → Credentials → System → Global credentials**:

   | ID | Credential type | Value |
   |---|---|---|
   | `ec2-deploy-key` | SSH Username with private key | Username `ci-deploy`; paste the contents of `ci-deploy-python-demo` (the private key). |
   | `ec2-known-hosts` | Secret file | Upload the verified `ec2-known-hosts` file. |

7. Configure the non-secret Jenkins environment variable `EC2_HOST` with the EC2 DNS name or IP. For a simple lab, set it under **Manage Jenkins → System → Global properties → Environment variables**. In a real multi-environment setup, use folder/job-scoped configuration rather than a global host value.
8. Create a **Multibranch Pipeline** job. Add the Git repository as a branch source. Configure credentials if the repository is private. Set the build configuration to use `Jenkinsfile` at the repository root.
9. Ensure the `main` branch exists. Run **Scan Multibranch Pipeline Now**, then open the branch job and start the build.
10. The pipeline runs Validate, Test and Package. On `main`, the Deploy stage pauses for confirmation. Approve it to deploy. The Smoke test stage then checks `/health` over SSH.
11. Open `http://EC2_PUBLIC_DNS_OR_IP:8000/` from an IP allowed by the security group to see the sample application. The response includes the release version and host name.

**Local-lab limitation:** This Docker image installs Python on the Jenkins container and uses `agent any` to keep the demo easy to follow. That means the controller also executes the build in this disposable lab. Do not copy this controller-as-agent design into production. Use dedicated, isolated Jenkins agents when Jenkins is retained.

To stop the lab Jenkins service:

```bash
docker compose down
```

To remove the Jenkins home volume and all local Jenkins configuration, use `docker compose down -v`. This is destructive.

## 9. Migrate the pipeline to GitLab CI/CD

The destination pipeline is `.gitlab-ci.yml`. It preserves the same five logical steps as the Jenkins pipeline.

### Step 1: Add GitLab CI/CD variables

In the GitLab project, open **Settings → CI/CD → Variables** and add:

| Key | Type | Example value | Notes |
|---|---|---|---|
| `EC2_HOST` | Variable | EC2 DNS name or IP | Deployment target. Protect it so it is only available to protected refs. |
| `SSH_PRIVATE_KEY` | File | Contents of `ci-deploy-python-demo` | Set the variable type to **File**. The key must end with a newline. SSH private keys contain whitespace, so GitLab's SSH-key instructions require file-type handling and visible visibility. Protect it and limit its environment scope where applicable. |
| `SSH_KNOWN_HOSTS` | File | Contents of `ec2-known-hosts` | Set the variable type to **File**. The host key must have been collected and verified from a trusted network. Protect it as well. |

The deploy user is fixed to `ci-deploy` in the example pipeline. Change that in `.gitlab-ci.yml` if your target user is different.

Do not place private keys or passwords in `.gitlab-ci.yml`, the repository, job output or shell command arguments. Do not print the contents of file variables. Make `main` a protected branch if you protect the deployment credentials.

### Step 2: Make sure a runner is available

Open the project's **Settings → CI/CD → Runners** and confirm that an eligible runner can pick up jobs.

- With GitLab-hosted runners, verify that the runner is enabled for the project and that the EC2 host is reachable through a permitted network path.
- With a self-managed runner, configure a Docker executor and ensure its host can reach the EC2 deployment target on TCP/22.
- If runner tags are mandatory, add the matching `tags:` list to the relevant jobs in `.gitlab-ci.yml`.

For a private production EC2 instance, a self-managed runner inside the VPC is generally a better fit than making the instance publicly reachable.

### Step 3: Validate the YAML

Before pushing, validate the `.gitlab-ci.yml` file using **Build → Pipeline editor → Validate** or the CI Lint tool. This catches YAML and some pipeline-logic errors before a real run.

### Step 4: Commit and push

```bash
git add .gitlab-ci.yml README.md

git commit -m "Add GitLab CI pipeline for Python EC2 deployment"
git push origin main
```

### Step 5: Follow the GitLab pipeline

The expected sequence is:

1. `validate_python` – checks the Python version and compiles the source/tests to catch syntax errors.
2. `test_python` – installs the dependencies in an isolated virtual environment and runs unit tests.
3. `package_app` – creates a tar archive plus SHA-256 checksum and stores both as GitLab job artifacts for one week.
4. `deploy_to_ec2` – appears as a manual job on the default branch. Start it to transfer and deploy the release.
5. `enable_smoke_test` – after deployment succeeds, connects over SSH and checks the application's health endpoint on the EC2 host.

The `deploy_to_ec2` job is deliberately manual. This keeps a human decision between a successful test/package run and a change to the EC2 environment. The pipeline is configured so that the manual deployment blocks later verification until it is started and succeeds. The `resource_group: staging` setting prevents two deployment jobs from changing the same staging target at the same time, and deployment/verification jobs are marked non-interruptible.

## 10. Jenkins-to-GitLab line-by-line migration walkthrough

Use this table while showing the files side by side in the video.

| What the Jenkinsfile does | What `.gitlab-ci.yml` does |
|---|---|
| `pipeline {}` | Top-level GitLab CI configuration. |
| `agent any` | Runner selection; the job's `image:` chooses the Python job environment when Docker executor is used. |
| `stages { ... }` | Top-level `stages:` array. |
| `stage('Validate')` | A job named `validate_python` with `stage: validate`. |
| `steps { sh '...' }` | `script: - ...` |
| `archiveArtifacts` | `artifacts: paths:` and `expire_in:` |
| `withCredentials` | File-type CI/CD variables such as `SSH_PRIVATE_KEY` and `SSH_KNOWN_HOSTS`. |
| Jenkins `input` step | GitLab `when: manual` rule on the deployment job. |
| `when { branch 'main' }` | `rules: if: '$CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH'` |
| Jenkins agent runs local shell commands | GitLab Runner starts a job container and runs shell commands inside it. |

The pipeline command sequence is intentionally similar. The significant change is where the pipeline definition is stored, how jobs are selected/executed and how credentials are injected.

## 11. Production migration checklist

Do not migrate a real Jenkins job by only copying its shell commands. Inventory the behaviour first.

### Jenkins discovery

- Jenkins job type: Freestyle, Declarative Pipeline, Scripted Pipeline or Multibranch Pipeline.
- Jenkins plugins used by the job and what each plugin contributes.
- Shared libraries, global variables, custom Groovy functions and shared scripts.
- Triggers: webhook, polling, cron/schedule, upstream/downstream job, manual trigger.
- Parameters, branch filters, tags and conditional stage logic.
- Build agents, labels, OS, installed tools, network access and concurrency.
- Build outputs, artifact retention and any dependency on workspace files.
- Credentials: SSH keys, tokens, cloud credentials, package repository credentials and their scope.
- Notifications, reports, approvals, rollback behaviour and audit requirements.

### GitLab readiness

- Git repository and branch strategy are available in GitLab.
- `.gitlab-ci.yml` is committed and validated.
- Runners have enough capacity and the required executor/tooling.
- Runner network access to package registries, external services and deployment targets is tested.
- CI/CD variables and external secrets are scoped to the correct project, branch and environment.
- Artifacts have sensible retention and do not contain secrets.
- Deployment jobs are restricted to the intended protected branches/environments.
- Pipeline rules correctly cover push, merge request, tag, scheduled and manual pipeline sources.
- Job timeouts, retries, cancellation, concurrency and failure behaviour are explicitly designed.
- Observability, notifications and audit needs are covered.

### Recommended cutover process

1. Inventory and document the current Jenkins pipeline's real behaviour.
2. Build the equivalent GitLab pipeline in a non-production environment.
3. Run both pipelines against the same commit and compare tests, package contents and deployment results.
4. Validate manual approvals, rollback, credentials, logs and notifications.
5. Choose a cutover window and stop Jenkins triggers for the migrated job only after GitLab is proven.
6. Keep the Jenkins job disabled but recoverable for an agreed rollback period; do not delete credentials or configuration immediately.
7. After the rollback period, remove obsolete Jenkins resources and credentials according to company policy.

## 12. Security and design notes for the video

### SSH is used here to keep the migration easy to understand

The sample demonstrates SSH file transfer because it is a familiar way to show a non-containerized EC2 deployment. It uses:

- A dedicated automation key, not a personal SSH key.
- A restricted `ci-deploy` Linux account.
- A root-owned deployment script with narrowly scoped sudo permission.
- A pre-populated and verified `known_hosts` file.
- A package checksum before deployment.
- A manual deployment gate on the default branch.
- A smoke test and best-effort symlink rollback.

Never use `StrictHostKeyChecking=no` as a production shortcut. Do not run `ssh-keyscan` dynamically in the CI job to trust whichever host key is returned at runtime.

### More mature AWS production option

For production AWS deployments, evaluate replacing long-lived SSH keys with GitLab OIDC federation to AWS IAM and an AWS Systems Manager deployment approach. GitLab can issue an ID token to a job; AWS can validate it and return temporary credentials for an appropriately scoped IAM role. Systems Manager Session Manager can manage EC2 instances without opening inbound SSH ports or maintaining SSH keys. This requires AWS IAM/OIDC setup, a managed EC2 instance, SSM Agent and the appropriate instance and pipeline permissions. It is a worthwhile next improvement, but it is kept separate from this beginner migration lab.

### Additional production considerations

- Protect the default branch and deployment environment. GitLab protected environments and deployment approvals have subscription-tier requirements; check the features available in your GitLab offering.
- Keep the runner separate from the application host. Use a dedicated runner host or runner fleet and restrict which projects can use privileged runners.
- Avoid privileged Docker executor configuration unless a job genuinely needs it.
- Pin job images by immutable digest for stronger reproducibility in production.
- Use dependency scanning, SAST and secret detection according to the GitLab tier and company security policy.
- Do not assume that a passing pipeline guarantees a safe production release. Add health checks, monitoring, rollback criteria and an operational owner.

## 13. Suggested YouTube video flow

**Suggested title:** Jenkins to GitLab CI/CD Migration | Real-World Python App Deployment on AWS EC2

**Thumbnail text:** `JENKINS → GITLAB`

### Opening hook

"Imagine your company already has applications running directly on EC2. The deployment pipeline is in Jenkins, but the source repositories are already in GitLab. Do we need to containerize the application or rebuild the infrastructure to migrate? No. In this video, we will migrate the CI/CD pipeline from Jenkins to GitLab, keep the Python application running directly on EC2, and compare both pipelines step by step."

### Suggested chapter structure

| Section | What to demonstrate |
|---|---|
| 00:00 – Introduction | The business scenario and what will, and will not, change. |
| 02:00 – CI/CD fundamentals | Explain CI, CD, Jenkins, GitLab and Runner in beginner language. |
| 07:00 – Why migrate? | Explain consolidation, maintenance, pipeline-as-code, visibility and trade-offs. |
| 12:00 – Architecture | Compare the before and after diagrams. |
| 16:00 – Sample Python app | Show the Flask endpoints, tests and EC2 `systemd` service. |
| 22:00 – Jenkins demo | Start the Jenkins container, configure credentials and run all five stages. |
| 32:00 – Pipeline mapping | Compare `Jenkinsfile` with `.gitlab-ci.yml` and explain each equivalent. |
| 40:00 – GitLab setup | Configure Runner availability and CI/CD variables. |
| 47:00 – GitLab demo | Run validation, tests, artifact packaging, manual deployment and smoke test. |
| 55:00 – Production considerations | Discuss private runners, SSH security, OIDC/SSM, approvals, cutover and rollback. |

Times are a suggested recording outline, not fixed chapter timings. Adjust them to the final edit.

### Closing message

"The important lesson is that migrating from Jenkins to GitLab does not mean that we must redesign or containerize the application. We can move the automation first, preserve the existing EC2 runtime, and then improve security, deployment controls and standardisation in later steps."

### Ready-to-copy YouTube description

```text
Can you migrate a Jenkins pipeline to GitLab CI/CD without containerizing your application?

In this hands-on DevOps project, we take a Python application deployed directly on AWS EC2 and migrate its CI/CD automation from Jenkins to GitLab. We start with the fundamentals in simple language, run the original Jenkins pipeline, then translate it into a GitLab CI/CD pipeline and deploy the same application to EC2.

What you will learn:
- Why engineering teams migrate from Jenkins to GitLab CI/CD
- Jenkins controller vs Jenkins agent vs GitLab Runner
- Jenkinsfile (Groovy) vs .gitlab-ci.yml (YAML)
- How to validate Python code and run unit tests in CI
- How to package a non-containerized Python application
- How GitLab job artifacts pass a release package between jobs
- How to deploy to EC2 over SSH using protected CI/CD variables
- How to add a manual deployment gate and a post-deployment health check
- Production considerations: private runners, SSH host-key verification, OIDC, AWS Systems Manager and rollback

Important: The Python application remains a normal application running on EC2 under systemd. Docker is used only to run Jenkins in the local demonstration and to provide isolated CI job environments. We are migrating the pipeline, not containerizing the application.

Project files and commands: See the repository linked with this video.

This is a learning lab. Review your organisation's security, IAM, network, dependency and deployment requirements before adapting the example to production.

#Jenkins #GitLabCI #DevOps #CICD #AWS #EC2 #Python #SRE
```

### Suggested YouTube search phrases

Jenkins to GitLab migration, Jenkins to GitLab CI/CD, migrate Jenkins pipeline to GitLab, Jenkinsfile to GitLab YAML, GitLab Runner tutorial, GitLab CI/CD for beginners, deploy Python application to AWS EC2, non-containerized application deployment, DevOps real-world project.

## 14. Troubleshooting

| Symptom | Likely cause and check |
|---|---|
| Jenkins container starts but the pipeline says `python3: not found` | Rebuild the custom image with `docker compose up -d --build`. Confirm the Dockerfile installs Python. |
| Jenkins cannot clone the repository | Check the repository URL and Jenkins Git credentials. Confirm the Multibranch Pipeline scans the correct branch. |
| Jenkins cannot find `ec2-deploy-key` | Confirm the credential ID is exactly `ec2-deploy-key` and its type is **SSH Username with private key**. |
| GitLab job is stuck in pending | No eligible runner is available, the runner is paused, or job tags do not match the runner tags. |
| GitLab reports invalid YAML | Use the Pipeline Editor/CI Lint and check indentation and quoting. |
| `Permission denied (publickey)` | Confirm the public key is in `/home/ci-deploy/.ssh/authorized_keys`, owner/modes are correct, and the job is using the matching private key. |
| SSH host key verification fails | Regenerate the host-key file from a trusted network after verifying the instance fingerprint. Do not disable host-key checking. |
| SSH connection times out | Check route tables, security groups, NACLs, runner egress and whether the EC2 target is reachable from the runner network. |
| `sudo: a password is required` | Check `/etc/sudoers.d/python-demo-deploy` with `visudo -cf` and confirm the command path and argument pattern. |
| Checksum validation fails | The uploaded archive and checksum do not match. Check both CI artifacts and rerun packaging. |
| systemd service fails | Inspect `sudo systemctl status python-demo` and `sudo journalctl -u python-demo -n 100 --no-pager`. |
| Health check fails | Check the active symlink, virtual environment, Gunicorn logs and port 8000 binding. The deploy script attempts to restore the previous symlink if one exists. |

## 15. Official documentation and research sources

Use these sources as the reference set when recording the explanation. Product documentation can change, so recheck the pages before publishing or reusing the lab.

1. [GitLab: Migrate from Jenkins](https://docs.gitlab.com/ci/migration/jenkins/) – Jenkins/GitLab concepts, feature mappings, planning checklist and migration steps.
2. [GitLab: Convert to GitLab CI/CD Flow](https://docs.gitlab.com/ci/migration/convert_to_gitlab_ci/) – AI-assisted pipeline analysis and conversion workflow; availability depends on GitLab version and configuration.
3. [GitLab: GitLab and Jenkins integration](https://docs.gitlab.com/integration/jenkins/) – interim integration options when Jenkins is retained during transition.
4. [GitLab: Docker executor](https://docs.gitlab.com/runner/executors/docker/) – how Docker-executor jobs run in separate containers.
5. [GitLab: Shell executor](https://docs.gitlab.com/runner/executors/shell/) – limitations of the shell executor; currently described as being in maintenance mode.
6. [AWS: Python in Amazon Linux 2023](https://docs.aws.amazon.com/linux/al2023/ug/python.html) – explains the system Python 3.9 and namespaced newer Python versions.
7. [GitLab: Using SSH keys with GitLab CI/CD](https://docs.gitlab.com/ci/jobs/ssh_keys/) – file-type keys, SSH agent setup and host-key verification.
8. [GitLab: CI/CD variables](https://docs.gitlab.com/ci/variables/) – masked/protected variables and security considerations.
9. [GitLab: Job artifacts](https://docs.gitlab.com/ci/jobs/job_artifacts/) – storing pipeline outputs and artifact expiry.
10. [GitLab: CI/CD YAML syntax reference](https://docs.gitlab.com/ci/yaml/) – pipeline and job keywords.
11. [GitLab: Pipeline editor](https://docs.gitlab.com/ci/pipeline_editor/) – configuration validation and pipeline simulation.
12. [GitLab: AWS OIDC federation](https://docs.gitlab.com/ci/cloud_services/aws/) – use ID tokens to obtain temporary AWS credentials.
13. [AWS: Systems Manager Session Manager](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager.html) – managed EC2 access without inbound ports or SSH key management.
14. [AWS: EC2 user data](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/user-data.html) – boot-time instance configuration.
15. [Jenkins: Running Jenkins in Docker](https://www.jenkins.io/doc/book/installing/docker/) – official Jenkins Docker image and local setup.
16. [PyPI: Flask](https://pypi.org/project/Flask/) – package release history and compatibility metadata.
17. [PyPI: Gunicorn](https://pypi.org/project/gunicorn/) – package release history and compatibility metadata.

---

## Lab scope and disclaimer

This repository is a self-contained teaching example designed to explain the migration mechanics. It is not a ready-made production deployment standard. Review network access, IAM, secrets, runner isolation, dependency versions, deployment permissions, application configuration, monitoring and rollback requirements with your platform/security teams before adapting it to a real environment.
