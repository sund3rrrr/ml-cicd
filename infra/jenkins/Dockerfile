# ---------- Jenkins з Docker CLI, плагінами та Configuration as Code ----------
FROM jenkins/jenkins:lts-jdk21

USER root
# Docker CLI + buildx: Jenkins керує Docker хостової машини через змонтований /var/run/docker.sock
RUN apt-get update \
 && apt-get install -y --no-install-recommends docker-cli docker-buildx curl \
 && rm -rf /var/lib/apt/lists/* \
 # Gitea віддає посилання для клонування з ROOT_URL (http://localhost:3000), а з контейнера
 # Jenkins Gitea доступна за ім'ям сервісу — git підміняє адресу
 && git config --system url."http://gitea:3000/".insteadOf "http://localhost:3000/"

# Плагіни встановлюються під час збирання образу — без ручного майстра налаштування
COPY plugins.txt /usr/share/jenkins/ref/plugins.txt
RUN jenkins-plugin-cli --plugin-file /usr/share/jenkins/ref/plugins.txt

# Конфігурація Jenkins (користувач, облікові дані, сервер Gitea, job) — у коді
COPY casc.yaml /etc/jenkins/casc.yaml
ENV CASC_JENKINS_CONFIG=/etc/jenkins/casc.yaml \
    JAVA_OPTS="-Djenkins.install.runSetupWizard=false"
