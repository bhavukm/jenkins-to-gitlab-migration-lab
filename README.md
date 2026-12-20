# Jenkins to GitLab CI/CD Migration: Python Application on EC2

A beginner-friendly, production-inspired demo showing how to move an existing Python application's pipeline from Jenkins to GitLab CI/CD.

**The application will continue running directly on an EC2 instance. We are changing the CI/CD platform, not the application hosting platform.**

---

## 1. Why are we doing this migration?

In our company, many applications are already managed through GitLab. Most of them are containerized and are deployed to Amazon EKS using GitLab CI/CD pipelines.

One of our existing Python applications follows a different approach:

- Its CI/CD pipeline currently runs in Jenkins.
- Jenkins is installed directly on an Ubuntu-based EC2 instance.
- The Python application is deployed directly to an EC2 instance.
- The application is not containerized today.

We want to bring this application's pipeline into GitLab because GitLab is already the common platform used by our other application teams.

Our migration will happen in two phases:

1. **Current phase:** Move the pipeline from Jenkins to GitLab CI/CD. Keep the Python application running on the same EC2-based deployment model.
2. **Possible future phase:** Containerize the Python application and move it to our existing Amazon EKS platform.

The second phase is not part of this demo. We are not moving the application to EKS today.

### Benefits of this first phase

- **One common CI/CD platform:** Our teams can manage more application pipelines through GitLab.
- **Simpler day-to-day work:** Developers can find the source code, pipeline configuration and pipeline results in the same GitLab project.
- **Consistent process:** This application can follow the same GitLab CI/CD approach already used by other projects.
- **Reduced Jenkins dependency:** Once the migration is complete, this application's pipeline no longer depends on our Jenkins server.
- **A future modernization path:** We can consider Docker and EKS later without combining that work with the CI/CD migration.

Jenkins is not a bad tool. We are migrating because GitLab is already our organisation's standard platform for these projects.

---

## 2. What changes and what stays the same?

### Before migration

```text
Developer pushes code to GitLab
              |
              v
       GitLab repository
              |
              v
      Jenkins pipeline
   (Ubuntu EC2 instance)
              |
              | SSH deployment
              v
     Application EC2 instance
              |
              v
     Python app runs directly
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
              | SSH deployment
              v
     Same application EC2 instance
              |
              v
     Python app runs directly
```

| Component | What happens? |
|---|---|
| Source code | Remains in the GitLab repository. |
| Pipeline definition | Changes from `Jenkinsfile` to `.gitlab-ci.yml`. |
| Pipeline execution | Moves from Jenkins to GitLab Runner. |
| Python application | No change. |
| Application EC2 instance | No change. |
| Deployment approach | Remains a direct deployment to EC2. |
| Docker and EKS | Future scope, not part of this migration. |

**Important:** Jenkins itself will be installed directly on an Ubuntu EC2 instance. We will not run Jenkins in Docker for this demo. The Python application will also run directly on its EC2 host, not inside a container.

---

## 3. What will we build in this demo?

We will use a small Python Flask application and run the same deployment flow first through Jenkins and then through GitLab.

The pipeline has five simple stages:

| Stage | What happens? |
|---|---|
| 1. Validate | Check the Python version and validate the application code. |
| 2. Test | Install dependencies and run unit tests. |
| 3. Package | Create an archive containing the application files. |
| 4. Deploy | Manually approve and deploy the application to EC2. |
| 5. Verify | Call the application's `/health` endpoint to confirm that it is running. |

The Jenkins and GitLab pipeline files perform the same tasks. The main difference is the platform and pipeline configuration format.

---

## 4. Demo architecture and AWS resources

For this demo, use two EC2 instances. Keeping Jenkins and the application on separate instances makes the migration easier to understand and is closer to a typical enterprise setup.

| EC2 instance | Operating system | Purpose |
|---|---|---|
| Jenkins server | Ubuntu Server 24.04 LTS | Runs Jenkins and the original pipeline. |
| Application server | Amazon Linux 2023 | Runs the Python application directly on EC2. |

The application server remains the same before and after the migration.

### Security group access

Keep the access limited to the required sources:

- Jenkins EC2: allow SSH (22) from your administrator IP and Jenkins web access (8080) from your administrator IP or corporate network.
- Application EC2: allow SSH (22) from the Jenkins EC2 security group for the Jenkins demo.
- Application EC2: allow port 8000 from your IP only if you want to open the demo application in a browser.
- During the GitLab phase, allow SSH from the GitLab Runner's network/security group instead of the Jenkins EC2 security group.

Do not expose Jenkins port 8080 or application SSH port 22 to the whole internet. For a private application EC2 instance, the GitLab Runner must have approved network connectivity to it.

---

## 5. Project files

```text
jenkins-to-gitlab-migration-lab/
├── app.py                         # Sample Python Flask application
├── requirements.txt               # Python dependencies
├── tests/
│   └── test_app.py                # Unit tests
├── Jenkinsfile                    # Original Jenkins pipeline
├── .gitlab-ci.yml                 # GitLab CI/CD pipeline
├── infra/
│   └── ec2-user-data.sh            # Initial setup for the application EC2 host
└── scripts/
    ├── deploy-via-ssh.sh           # Deploys a release to the application EC2 host
    └── smoke-test-via-ssh.sh       # Checks the application after deployment
```

---

## 6. Prerequisites

You will need:

- An AWS account with permission to launch EC2 instances and configure security groups.
- One Ubuntu Server 24.04 EC2 instance for Jenkins.
- One Amazon Linux 2023 EC2 instance for the Python application.
- A GitLab project containing this demo repository.
- A deployment SSH key pair for the `ci-deploy` user on the application EC2 instance.
- A GitLab Runner that can run Docker-based jobs and reach the application EC2 instance over SSH.

For a small Jenkins lab, use an instance with at least 4 GB RAM and sufficient disk space. Jenkins documentation recommends 4 GB or more of RAM and 50 GB or more of disk for a small team.

---

## 7. Step one: prepare the application EC2 instance

This is the EC2 instance where the Python application will run. It is separate from the Jenkins server.

1. Launch an **Amazon Linux 2023** EC2 instance.
2. During instance launch, add the contents of `infra/ec2-user-data.sh` to the EC2 User data field.
3. The script prepares the application directory, creates the `ci-deploy` account and configures the Python application as a `systemd` service.
4. Create a dedicated SSH key pair for CI/CD deployment. For this demo, you can create it on your administrator machine:

   ```bash
   ssh-keygen -t ed25519 -f ec2-demo-deploy -N "" -C "ci-deploy-demo"
   ```

5. Add the **public key** (`ec2-demo-deploy.pub`) to `/home/ci-deploy/.ssh/authorized_keys` on the application EC2 instance. Make sure the `.ssh` directory has permission `700` and `authorized_keys` has permission `600`.
6. Keep the **private key** (`ec2-demo-deploy`) safe. We will add it to Jenkins credentials first and then to GitLab CI/CD variables.
7. Create a `known_hosts` file for the application instance. You can collect the public host key with `ssh-keyscan -H APPLICATION_EC2_PUBLIC_DNS > known_hosts`, but verify the fingerprint through a trusted channel before trusting it.
8. Confirm that the Jenkins EC2 instance can connect to the application EC2 instance over SSH.

The application listens on port `8000`. The pipeline performs the health check locally on the application host over SSH, so port `8000` does not need to be open to the internet.

---

## 8. Step two: launch the Jenkins server on Ubuntu EC2

### 8.1 Launch the EC2 instance

1. Launch an EC2 instance using **Ubuntu Server 24.04 LTS**.
2. For this small demo, choose an instance with around 4 GB RAM and a suitable disk volume.
3. Configure the Jenkins security group as described in Section 4.
4. Connect to the instance using SSH:

   ```bash
   ssh -i your-ec2-key.pem ubuntu@JENKINS_EC2_PUBLIC_IP
   ```

### 8.2 Install Java and basic tools

Jenkins requires Java to run. Install Java 21 and the tools used by our sample pipeline:

```bash
sudo apt update
sudo apt install -y fontconfig openjdk-21-jre wget git \
  python3 python3-venv python3-pip openssh-client tar
```

Confirm Java and Python are available:

```bash
java -version
python3 --version
```

### 8.3 Install Jenkins LTS

Add the official Jenkins LTS package repository and install Jenkins:

```bash
sudo mkdir -p /etc/apt/keyrings

sudo wget -O /etc/apt/keyrings/jenkins-keyring.asc \
  https://pkg.jenkins.io/debian-stable/jenkins.io-2026.key

echo "deb [signed-by=/etc/apt/keyrings/jenkins-keyring.asc]" \
  https://pkg.jenkins.io/debian-stable binary/ | \
  sudo tee /etc/apt/sources.list.d/jenkins.list > /dev/null

sudo apt update
sudo apt install -y jenkins
```

Enable and start the Jenkins service:

```bash
sudo systemctl enable --now jenkins
sudo systemctl status jenkins
```

Jenkins listens on port `8080` by default.

### 8.4 Complete the Jenkins initial setup

1. Open the following URL in your browser:

   ```text
   http://JENKINS_EC2_PUBLIC_IP:8080
   ```

2. Retrieve the initial administrator password on the EC2 instance:

   ```bash
   sudo cat /var/lib/jenkins/secrets/initialAdminPassword
   ```

3. Enter the password in the Jenkins setup page.
4. Install the suggested plugins and create your administrator user.
5. Confirm that you can access the Jenkins dashboard.

For this small demo, the pipeline will execute on the Jenkins EC2 instance itself. Make sure the built-in node has an executor available. In a production Jenkins environment, use a separate Jenkins agent for build workloads rather than running builds on the controller.

### 8.5 Configure Jenkins for the pipeline

Make sure these plugins are available:

- Pipeline
- Git
- Credentials Binding
- SSH Credentials

Add the following Jenkins credentials under **Manage Jenkins → Credentials**:

| Credential ID | Credential type | Value |
|---|---|---|
| `ec2-deploy-key` | SSH Username with private key | Username: `ci-deploy`; private key: contents of `ec2-demo-deploy`. |
| `ec2-known-hosts` | Secret file | A `known_hosts` file containing the verified SSH host key of the application EC2 instance. |

Also add `EC2_HOST` as a Jenkins environment variable. Set its value to the public or private DNS name/IP address of the application EC2 instance, depending on your network setup.

The pipeline reads these credential IDs and the `EC2_HOST` variable. Do not put private keys or passwords in the Jenkinsfile or in the Git repository.

---

## 9. Step three: run the existing pipeline in Jenkins

The purpose of this step is to establish the current working deployment before migrating it.

1. Confirm that the project repository is available in GitLab and contains the `Jenkinsfile`.
2. In Jenkins, create a **Multibranch Pipeline** job.
3. Configure the Git repository URL and the credentials Jenkins needs to read the private repository, if applicable.
4. Configure the job to discover the `main` branch.
5. Save the job and run a branch scan.
6. Open the pipeline for the `main` branch and run it.
7. Observe the five stages: Validate, Test, Package, Deploy and Verify.
8. Approve the deployment when Jenkins pauses for manual approval.

After the pipeline succeeds, open the application using:

```text
http://APPLICATION_EC2_PUBLIC_IP:8000/
```

The health endpoint is:

```text
http://APPLICATION_EC2_PUBLIC_IP:8000/health
```

If you do not want to expose port `8000`, run the health check through the pipeline or connect to the application EC2 instance and run:

```bash
curl http://127.0.0.1:8000/health
```

At this point, we have a working example of the existing Jenkins-based deployment.

---

## 10. Step four: migrate the pipeline to GitLab CI/CD

Now we will stop using the Jenkinsfile for this project and use `.gitlab-ci.yml` instead.

### 10.1 Add the GitLab pipeline file

The `.gitlab-ci.yml` file is already included in the project root. Push it to the same GitLab repository that contains the Python application.

### 10.2 Configure GitLab CI/CD variables

In the GitLab project, open **Settings → CI/CD → Variables** and create these variables:

| Variable | Type | Value |
|---|---|---|
| `EC2_HOST` | Variable | DNS name or IP address of the application EC2 instance. |
| `SSH_PRIVATE_KEY` | File | The private key for the `ci-deploy` user. |
| `SSH_KNOWN_HOSTS` | File | The verified SSH host key for the application EC2 instance. |

Keep the private key out of the repository and pipeline logs. Protect deployment variables so they are available only to the branches/environments authorised to deploy. GitLab file-type variables are suitable for multiline SSH key and known-hosts content.

### 10.3 Check the GitLab Runner

Make sure the project has an enabled GitLab Runner that can run the Docker executor jobs defined by the pipeline.

The runner must also be able to reach the application EC2 instance over SSH. If the application EC2 instance is private, use a self-managed runner with approved network connectivity to the VPC, such as an existing runner used by your organisation's other deployments.

### 10.4 Run the GitLab pipeline

1. Open the GitLab project and confirm that `.gitlab-ci.yml` is in the repository root.
2. Validate the file using **Build → Pipeline editor**.
3. Push a commit to the default branch.
4. Open **Build → Pipelines** and watch the jobs run.
5. Once validation, testing and packaging succeed, manually start the `deploy_to_ec2` job.
6. Confirm that the final health-check job succeeds.
7. Open the application URL or call `/health` to confirm that the application is still running on the same EC2 instance.

After GitLab deployment is verified, disable the old Jenkins job for this application. Keep the Jenkins job available until the new pipeline has been tested and accepted.

---

## 11. Jenkins and GitLab: simple comparison

| Jenkins | GitLab CI/CD |
|---|---|
| `Jenkinsfile` | `.gitlab-ci.yml` |
| Jenkins server | GitLab platform plus GitLab Runner |
| Jenkins agent/executor | GitLab Runner |
| Pipeline stages | Pipeline stages |
| Pipeline steps | Job `script` commands |
| Jenkins credentials | GitLab CI/CD variables |

The pipeline commands are largely the same. We are changing the pipeline definition and the system that executes it.

---

## 12. What can happen in the future?

This demo intentionally ends after the CI/CD migration. The Python application continues running directly on EC2.

A separate future project could:

1. Create a Dockerfile for the Python application.
2. Build and test a container image through GitLab CI/CD.
3. Push the image to Amazon ECR.
4. Deploy the container to the existing Amazon EKS platform.

That would be an application modernization project. It is not required for the Jenkins-to-GitLab migration shown here.

---

## Key message for this video

**We are not moving the Python application from EC2 to EKS today. We are only moving its CI/CD pipeline from Jenkins to GitLab because GitLab is already the platform used by our other applications. Containerization and EKS deployment can be considered later as a separate phase.**

---

## Official references

- [Jenkins: Installing Jenkins on Linux (Ubuntu/Debian)](https://www.jenkins.io/doc/book/installing/linux/)
- [Jenkins: Java support policy](https://www.jenkins.io/doc/administration/requirements/java/)
- [GitLab: Migrate from Jenkins](https://docs.gitlab.com/ci/migration/jenkins/)
- [GitLab: Docker executor](https://docs.gitlab.com/runner/executors/docker/)
- [GitLab: Using SSH keys with CI/CD](https://docs.gitlab.com/ci/jobs/ssh_keys/)
