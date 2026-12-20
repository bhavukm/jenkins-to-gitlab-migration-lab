pipeline {
    agent any

    options {
        timestamps()
        timeout(time: 30, unit: 'MINUTES')
        disableConcurrentBuilds()
    }

    stages {
        stage('1 - Validate') {
            steps {
                sh 'python3 --version'
                sh 'python3 -m compileall -q app.py tests'
            }
        }

        stage('2 - Test') {
            steps {
                sh 'python3 -m venv .venv'
                sh '. .venv/bin/activate && python -m pip install --upgrade pip'
                sh '. .venv/bin/activate && pip install -r requirements.txt'
                sh '. .venv/bin/activate && python -m unittest discover -s tests -v'
            }
        }

        stage('3 - Package') {
            steps {
                sh 'mkdir -p dist'
                sh 'tar --exclude=.git --exclude=.venv --exclude=dist -czf dist/python-demo.tar.gz app.py requirements.txt'
                sh '''sha256sum dist/python-demo.tar.gz | awk '{print $1}' > dist/python-demo.tar.gz.sha256'''
                archiveArtifacts artifacts: 'dist/python-demo.tar.gz,dist/python-demo.tar.gz.sha256', fingerprint: true
            }
        }

        stage('4 - Deploy to EC2') {
            when {
                branch 'main'
            }
            steps {
                input message: 'Deploy this tested release to the demo EC2 instance?', ok: 'Deploy'
                withCredentials([
                    sshUserPrivateKey(credentialsId: 'ec2-deploy-key', keyFileVariable: 'SSH_PRIVATE_KEY'),
                    file(credentialsId: 'ec2-known-hosts', variable: 'SSH_KNOWN_HOSTS')
                ]) {
                    sh '''
                        export EC2_HOST="$EC2_HOST"
                        export EC2_USER="ci-deploy"
                        export RELEASE_ID="$(git rev-parse --short=12 HEAD)"
                        export ARCHIVE_PATH="dist/python-demo.tar.gz"
                        ./scripts/deploy-via-ssh.sh
                    '''
                }
            }
        }

        stage('5 - Smoke test') {
            when {
                branch 'main'
            }
            steps {
                withCredentials([
                    sshUserPrivateKey(credentialsId: 'ec2-deploy-key', keyFileVariable: 'SSH_PRIVATE_KEY'),
                    file(credentialsId: 'ec2-known-hosts', variable: 'SSH_KNOWN_HOSTS')
                ]) {
                    sh '''
                        export EC2_HOST="$EC2_HOST"
                        export EC2_USER="ci-deploy"
                        ./scripts/smoke-test-via-ssh.sh
                    '''
                }
            }
        }
    }

    post {
        always {
            echo 'Jenkins pipeline execution finished.'
        }
    }
}
