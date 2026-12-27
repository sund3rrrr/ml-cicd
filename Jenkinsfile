// CI для pull request'ів ml-app.
// Запускається автоматично: pull request у Gitea -> webhook -> Jenkins (Multibranch Pipeline).
// Jenkins керує Docker хостової машини через змонтований /var/run/docker.sock.
pipeline {
  agent any

  options {
    timestamps()
    disableConcurrentBuilds()
    buildDiscarder(logRotator(numToKeepStr: '20'))
  }

  stages {
    stage('Info') {
      steps {
        script {
          // тег образу: pr-<номер>-<збірка>; у тегах Docker лише малі літери
          env.TAG = "${env.BRANCH_NAME}-${env.BUILD_NUMBER}".toLowerCase()
          env.IMAGE = "ml-app:${env.TAG}"
        }
        echo "Pull request #${env.CHANGE_ID}: ${env.CHANGE_TITLE}"
        echo "Гілка ${env.CHANGE_BRANCH} -> ${env.CHANGE_TARGET}, автор ${env.CHANGE_AUTHOR}"
        sh 'git log -1 --format="Коміт %h: %s"'
        sh 'docker version --format "Docker Engine {{.Server.Version}}"'
      }
    }

    stage('Build') {
      steps {
        // збірка застосунку: образ із залежностями, кодом, тестами і навченою моделлю
        sh 'docker build -t "$IMAGE" .'
        sh 'docker image ls "$IMAGE"'
      }
    }

    stage('Test') {
      steps {
        // тести виконуються в щойно зібраному образі; звіт JUnit копіюється в workspace
        sh 'docker run --name "test-$TAG" "$IMAGE" pytest --junitxml=/tmp/report.xml'
      }
      post {
        always {
          sh 'docker cp "test-$TAG:/tmp/report.xml" report.xml || true'
          sh 'docker rm -f "test-$TAG" || true'
          junit allowEmptyResults: true, testResults: 'report.xml'
        }
      }
    }

    stage('Model check') {
      steps {
        // метрики моделі, навченої під час збирання образу
        sh 'docker run --rm "$IMAGE" cat /model/metrics.json'
      }
    }
  }

  post {
    success { echo "CI пройдено: образ $IMAGE зібрано, тести успішні" }
    failure { echo "CI не пройдено — див. лог етапу з помилкою" }
  }
}
