# Jenkins to GitLab CI/CD Migration: Python Application on EC2

A simple, production-inspired demo showing how to move an existing Python application's CI/CD pipeline from Jenkins to GitLab without changing how the application is deployed.

## 1. Why are we doing this migration?

In our company, many applications are already managed through GitLab CI/CD. Most of these applications are containerized and are deployed to Amazon EKS using GitLab pipelines.

However, one of our existing Python applications is different:

- Its source code and deployment pipeline currently use Jenkins.
- Jenkins runs on an EC2 instance.
- The Python application is deployed directly onto another EC2 instance.
- The application is not running in a Docker container today.

We want to bring this application into the same GitLab platform that our other projects already use.

**Our first step is to migrate the CI/CD pipeline from Jenkins to GitLab. We are not changing the application's hosting model in this migration.** The Python application will continue running directly on EC2.

In a future phase, we may containerize the application and move it to our existing EKS platform. That is a separate activity and is outside the scope of this demo.

### Why does this make sense?

1. **One common CI/CD platform:** Our teams already use GitLab for other applications, so this project can follow the same approach.
2. **Easier day-to-day management:** Developers can find the source code, pipeline configuration and pipeline results in GitLab.
3. **Consistent way of working:** Teams can use familiar GitLab concepts and practices instead of maintaining a separate Jenkins pipeline for this application.
4. **Less Jenkins dependency:** Once the migration is complete, this application's pipeline no longer needs to run through the Jenkins server.
5. **A path for future improvement:** Moving the pipeline first gives us a simpler starting point if we decide to containerize the application and deploy it to EKS later.

Jenkins is not a bad tool, and this migration does not mean that Jenkins cannot do the same job. We are moving because GitLab is already the platform used by our other application teams.

## 2. What changes and what stays the same?

### Before migration

```text
Developer pushes code
        |
        v
Git repository
        |
        v
Jenkins pipeline
(Jenkins hosted on EC2)
        |
        v
Application EC2 instance
        |
        v
Python application runs directly on EC2
```

### After migration

```text
Developer pushes code to GitLab
        |
        v
GitLab repository
        |
        v
GitLab CI/CD pipeline
        |
        v
GitLab Runner
        |
        v
Same application EC2 instance
        |
        v
Python application runs directly on EC2
```

| Component | What happens in this migration? |
|---|---|
| Source code | Moves to, or is managed in, the GitLab project. |
| Pipeline definition | Changes from `Jenkinsfile` to `.gitlab-ci.yml`. |
| Pipeline execution | Moves from Jenkins to GitLab Runner. |
| Python application | No change. |
| Application EC2 instance | No change. |
| Deployment approach | Remains a direct deployment to EC2. |
| Docker and EKS | Not part of this phase. They may be considered in the future. |

**Important:** Jenkins will run in a Docker container in our local demo so that we can start it easily. This does not mean that the Python application is containerized. The application itself continues to run directly on EC2.

## 3. What will we build in this hands-on demo?

We will use a small Python Flask application and demonstrate the same deployment flow in Jenkins and GitLab.

The pipeline has five straightforward steps:

| Step | What happens? |
|---|---|
| 1. Validate | Check the Python version and validate the application code. |
| 2. Test | Install Python dependencies and run unit tests. |
| 3. Package | Create a release archive containing the application files. |
| 4. Deploy | After manual approval, copy the release to the EC2 instance and restart the application. |
| 5. Verify | Check the application's `/health` endpoint to confirm that it is running. |

The Jenkins and GitLab pipeline files perform the same five steps. The main difference is the pipeline syntax and the platform that executes it.

## 4. Project files

```text
jenkins-to-gitlab-migration-lab/
├── app.py                         # Sample Python application
├── requirements.txt               # Python dependencies
├── tests/
│   └── test_app.py                # Application unit tests
├── Jenkinsfile                    # Original Jenkins pipeline
├── .gitlab-ci.yml                 # Equivalent GitLab pipeline
├── Dockerfile.jenkins              # Jenkins image for the local demo
├── docker-compose.yml              # Starts Jenkins locally
├── infra/
│   └── ec2-user-data.sh            # Initial setup for the application EC2 instance
└── scripts/
    ├── deploy-via-ssh.sh           # Copies and deploys the release to EC2
    └── smoke-test-via-ssh.sh       # Checks the application after deployment
```

## 5. Prerequisites

You need:

- Docker and Docker Compose to run Jenkins locally.
- Git and a GitLab project where you can upload this project.
- An Amazon Linux 2023 EC2 instance to host the sample Python application.
- A GitLab Runner that can run the pipeline jobs.
- Network connectivity from the runner to the EC2 instance on SSH port 22.
- A dedicated SSH key for the deployment user.

For a private EC2 instance, use a self-managed GitLab Runner in the same VPC or in a network that has approved connectivity to the instance. Do not open SSH access to the entire internet.

## 6. Demo setup: application EC2 instance

1. Launch an Amazon Linux 2023 EC2 instance for the sample application.
2. Add the contents of `infra/ec2-user-data.sh` to the EC2 user-data field when launching the instance. This installs the Python runtime and prepares the application service and deployment user.
3. Create a dedicated SSH key pair for the deployment user. Add the public key to the `ci-deploy` user's `authorized_keys` file on EC2.
4. Keep the private key safe. We will add it to Jenkins credentials first and then to GitLab CI/CD variables.
5. Make sure the Jenkins demo environment and the GitLab Runner can reach the EC2 instance over SSH.

The sample application listens on port `8000`. The pipeline performs its health check over SSH against the instance itself, so you do not need to expose port 8000 publicly. You may temporarily allow access from your own IP if you want to open the application in a browser during the demo.

## 7. Demo part one: run the pipeline in Jenkins

The purpose of this part is to show the existing approach before migration.

1. Clone this repository to your local machine.
2. Start Jenkins:

   ```bash
   docker compose up -d --build
   ```

3. Get the initial Jenkins password:

   ```bash
   docker compose exec jenkins cat /var/jenkins_home/secrets/initialAdminPassword
   ```

4. Open `http://localhost:8080` and complete the Jenkins setup.
5. Create Jenkins credentials with these IDs:

   - `ec2-deploy-key`: SSH username `ci-deploy` and the deployment private key.
   - `ec2-known-hosts`: a file containing the verified SSH host key for the EC2 instance.

6. Configure `EC2_HOST` as a Jenkins environment variable with the EC2 DNS name or IP address.
7. Create a Jenkins Pipeline or Multibranch Pipeline job that uses the `Jenkinsfile` from this repository.
8. Run the pipeline and observe the five steps. Approve the deployment step when Jenkins asks for confirmation.

After deployment, the sample application should be available at:

```text
http://EC2_PUBLIC_DNS_OR_IP:8000/
```

The application also has a health endpoint:

```text
http://EC2_PUBLIC_DNS_OR_IP:8000/health
```

## 8. Demo part two: migrate the pipeline to GitLab

Now we will use the GitLab pipeline file instead of the Jenkinsfile.

### Step 1: Push the project to GitLab

Create a GitLab project and push this repository to it. The `.gitlab-ci.yml` file must be in the repository root.

### Step 2: Configure GitLab CI/CD variables

In the GitLab project, open **Settings → CI/CD → Variables** and add:

| Variable | Type | Value |
|---|---|---|
| `EC2_HOST` | Variable | Public or private DNS name/IP of the application EC2 instance. |
| `SSH_PRIVATE_KEY` | File | The private deployment key for the `ci-deploy` user. |
| `SSH_KNOWN_HOSTS` | File | The verified SSH host key for the EC2 instance. |

Keep the private key out of the repository. Protect deployment variables and the default branch according to your team's GitLab permissions.

### Step 3: Check the GitLab Runner

Make sure a runner is enabled for the project and can execute Docker-based jobs. The runner must be able to connect to the application EC2 instance over SSH for the deployment and verification steps.

### Step 4: Validate and run the pipeline

1. Open **Build → Pipeline editor** in GitLab and validate `.gitlab-ci.yml`.
2. Commit and push the file to the default branch.
3. Open **Build → Pipelines** and watch the jobs execute.
4. Once validation, testing and packaging succeed, manually start `deploy_to_ec2`.
5. Confirm that the final health-check job succeeds.

## 9. Jenkins and GitLab: simple comparison

| Jenkins | GitLab CI/CD |
|---|---|
| `Jenkinsfile` | `.gitlab-ci.yml` |
| Jenkins server | GitLab platform |
| Jenkins agent | GitLab Runner |
| Jenkins stages and steps | GitLab stages and jobs |
| Jenkins credentials | GitLab CI/CD variables |
| Jenkins build artifacts | GitLab job artifacts |

The pipeline commands are very similar. We are mainly changing the file format and moving pipeline execution from Jenkins to GitLab Runner.

## 10. What can we do in the future?

This demo intentionally stops after the CI/CD migration. The Python application remains on EC2.

A possible future phase could look like this:

1. Create a Dockerfile for the Python application.
2. Build and test the application container image through GitLab CI/CD.
3. Push the image to Amazon ECR.
4. Deploy the container to our existing Amazon EKS platform using the organisation's deployment approach.

That would be an application modernization project. It is not required to complete the Jenkins-to-GitLab pipeline migration.

## 11. Key message for this demo

**We are not moving the application from EC2 to EKS today. We are only moving its CI/CD pipeline from Jenkins to GitLab so that it follows the same platform already used by our other applications. Containerization and EKS deployment can be considered as a separate future step.**

## References

- [GitLab documentation: Migrate from Jenkins](https://docs.gitlab.com/ci/migration/jenkins/)
- [GitLab documentation: Docker executor](https://docs.gitlab.com/runner/executors/docker/)
- [GitLab documentation: CI/CD variables](https://docs.gitlab.com/ci/variables/)
- [GitLab documentation: SSH keys in CI/CD jobs](https://docs.gitlab.com/ci/jobs/ssh_keys/)
- [Jenkins documentation: Run Jenkins in Docker](https://www.jenkins.io/doc/book/installing/docker/)
