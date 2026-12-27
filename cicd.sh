#!/usr/bin/env bash
# =============================================================================
#  cicd.sh — ЛР-4: CI-стенд Gitea + Jenkins у контейнерах для ML-застосунку
#
#  Стенд:
#    ./cicd.sh up            запустити Gitea і Jenkins, створити користувача і токен
#    ./cicd.sh repo          створити репозиторій у Gitea і завантажити туди проект
#    ./cicd.sh webhook       створити webhook Gitea -> Jenkins на подію pull request
#    ./cicd.sh setup         усе разом: up + repo + webhook
#  Робота:
#    ./cicd.sh pr ["опис"]   нова гілка зі зміною + pull request (запускає pipeline)
#    ./cicd.sh builds        збірки Jenkins та їхній результат
#    ./cicd.sh log [PR-N]    лог pipeline (за замовчуванням — останній PR)
#    ./cicd.sh hooks         webhook репозиторію та остання доставка
#    ./cicd.sh ps            запущені контейнери (docker ps)
#    ./cicd.sh creds         адреси та облікові дані стенду
#  Локально (без CI):
#    ./cicd.sh test          зібрати образ застосунку і запустити тести
#    ./cicd.sh serve         запустити застосунок на http://localhost:8000
#    ./cicd.sh down          зупинити стенд (дані зберігаються)
# =============================================================================
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"

COMPOSE=(docker compose -f infra/docker-compose.yml)
ENV_FILE="infra/.env"
GITEA_URL="http://localhost:3000"
JENKINS_URL="http://localhost:8080"
REPO="ml-app"
HOOK_URL="http://jenkins:8080/gitea-webhook/post"   # адреса Jenkins у мережі compose

c_g=$'\e[32m'; c_y=$'\e[33m'; c_r=$'\e[31m'; c_c=$'\e[36m'; c_b=$'\e[1m'; c_0=$'\e[0m'
info() { echo "${c_c}[INFO]${c_0} $*"; }
ok()   { echo "${c_g}[ OK ]${c_0} $*"; }
warn() { echo "${c_y}[WARN]${c_0} $*"; }
die()  { echo "${c_r}[FAIL]${c_0} $*" >&2; exit 1; }
title(){ echo; echo "${c_b}=== $* ===${c_0}"; }

need_docker() { docker info >/dev/null 2>&1 || die "Docker не запущено"; }

# ---- облікові дані ----------------------------------------------------------
rand() { head -c 32 /dev/urandom | od -An -tx1 | tr -d ' \n' | head -c 20; }

load_env() {
  if [[ ! -f "$ENV_FILE" ]]; then
    info "Створюю $ENV_FILE з випадковими паролями"
    cat > "$ENV_FILE" <<EOF
GITEA_ADMIN=mlops
GITEA_ADMIN_PASSWORD=$(rand)
GITEA_TOKEN=
JENKINS_ADMIN=admin
JENKINS_ADMIN_PASSWORD=$(rand)
EOF
  fi
  set -a; source "$ENV_FILE"; set +a
}

set_env() { # set_env KEY VALUE — записати значення в .env
  sed -i "s|^$1=.*|$1=$2|" "$ENV_FILE"
  export "$1=$2"
}

gitea_api() { # gitea_api METHOD PATH [JSON] — JSON через stdin, щоб не зіпсувати UTF-8 в аргументах
  printf '%s' "${3:-}" | curl -fsS -X "$1" "$GITEA_URL/api/v1$2" -H "Authorization: token $GITEA_TOKEN" \
       -H "Content-Type: application/json" ${3:+--data-binary @-}
}
jenkins_api() { curl -gfsS -u "$JENKINS_ADMIN:$JENKINS_ADMIN_PASSWORD" "$JENKINS_URL$1"; }

wait_url() { # wait_url URL секунд
  for ((i = 0; i < $2; i++)); do curl -fs -o /dev/null "$1" && return 0; sleep 2; done
  return 1
}

json() { python -c "import sys, json; d = json.load(sys.stdin); $1"; }

# ---- стенд ------------------------------------------------------------------
cmd_up() {
  need_docker; load_env
  info "Запускаю Gitea"
  "${COMPOSE[@]}" up -d gitea
  wait_url "$GITEA_URL/api/healthz" 60 || die "Gitea не відповідає"
  ok "Gitea: $GITEA_URL"

  # адміністратор Gitea (він же власник репозиторію) і токен для Jenkins
  if ! docker exec -u git gitea gitea admin user list | grep -qw "$GITEA_ADMIN"; then
    docker exec -u git gitea gitea admin user create --admin --username "$GITEA_ADMIN" \
      --password "$GITEA_ADMIN_PASSWORD" --email "$GITEA_ADMIN@example.local" --must-change-password=false >/dev/null
    ok "Створено користувача Gitea $GITEA_ADMIN"
  fi
  if [[ -z "${GITEA_TOKEN:-}" ]]; then
    local token
    token="$(docker exec -u git gitea gitea admin user generate-access-token --username "$GITEA_ADMIN" \
      --token-name "jenkins-$(date +%s)" --scopes all --raw)"
    set_env GITEA_TOKEN "$token"
    ok "Створено токен доступу для Jenkins"
  fi

  info "Збираю і запускаю Jenkins (перший раз — завантаження плагінів, кілька хвилин)"
  "${COMPOSE[@]}" up -d --build jenkins
  wait_url "$JENKINS_URL/login" 120 || die "Jenkins не відповідає: docker logs jenkins"
  ok "Jenkins: $JENKINS_URL"
  cmd_ps
}

cmd_repo() {
  load_env
  if gitea_api GET "/repos/$GITEA_ADMIN/$REPO" >/dev/null 2>&1; then
    info "Репозиторій $GITEA_ADMIN/$REPO вже існує"
  else
    gitea_api POST /user/repos "{\"name\":\"$REPO\",\"default_branch\":\"main\",\"description\":\"Wine classification API — ЛР-4\"}" >/dev/null
    ok "Створено репозиторій $GITEA_URL/$GITEA_ADMIN/$REPO"
  fi
  git -c http.extraHeader="Authorization: token $GITEA_TOKEN" \
    push -q "$GITEA_URL/$GITEA_ADMIN/$REPO.git" HEAD:main
  ok "Проект завантажено в гілку main"
}

cmd_webhook() {
  load_env
  local hooks; hooks="$(gitea_api GET "/repos/$GITEA_ADMIN/$REPO/hooks")"
  if grep -q "$HOOK_URL" <<<"$hooks"; then
    info "Webhook вже налаштовано"
  else
    gitea_api POST "/repos/$GITEA_ADMIN/$REPO/hooks" "{
      \"type\": \"gitea\", \"active\": true, \"events\": [\"pull_request\"],
      \"config\": {\"url\": \"$HOOK_URL\", \"content_type\": \"json\"}}" >/dev/null
    ok "Створено webhook: подія pull_request -> $HOOK_URL"
  fi
  cmd_hooks
}

cmd_setup() { cmd_up; cmd_repo; cmd_webhook; }

# ---- pull request -------------------------------------------------------------
cmd_pr() { # cmd_pr ["опис зміни"]
  load_env
  local msg="${1:-Demo change $(date '+%Y-%m-%d %H:%M:%S')}"
  local branch; branch="feature/pr-$(date +%Y%m%d-%H%M%S)"
  local wt; wt="$(mktemp -d)"
  # окремий робочий каталог (git worktree), щоб не чіпати поточну гілку
  git fetch -q "$GITEA_URL/$GITEA_ADMIN/$REPO.git" main
  git worktree add -q -b "$branch" "$wt" FETCH_HEAD
  echo "- $(date '+%Y-%m-%d %H:%M'): $msg" >> "$wt/CHANGELOG.md"
  git -C "$wt" add CHANGELOG.md
  git -C "$wt" commit -q -m "$msg"
  git -C "$wt" -c http.extraHeader="Authorization: token $GITEA_TOKEN" \
    push -q "$GITEA_URL/$GITEA_ADMIN/$REPO.git" "$branch"
  git worktree remove --force "$wt"; git branch -q -D "$branch"
  ok "Гілку $branch завантажено в Gitea"

  local pr
  pr="$(gitea_api POST "/repos/$GITEA_ADMIN/$REPO/pulls" \
    "{\"title\":\"$msg\",\"head\":\"$branch\",\"base\":\"main\",\"body\":\"Зміна для перевірки CI (ЛР-4)\"}" \
    | json 'print(d["number"])')"
  ok "Створено pull request #$pr: $GITEA_URL/$GITEA_ADMIN/$REPO/pulls/$pr"
  info "Gitea надсилає webhook, Jenkins запускає pipeline PR-$pr. Очікую результат..."
  wait_build "PR-$pr"
}

wait_build() { # wait_build PR-N — дочекатися завершення збірки і показати лог
  local job="$1" res=""
  for ((i = 0; i < 90; i++)); do
    res="$(jenkins_api "/job/$REPO/job/$job/lastBuild/api/json" 2>/dev/null \
      | json 'print("RUNNING" if d["building"] else d["result"])' 2>/dev/null || true)"
    [[ -n "$res" && "$res" != "RUNNING" ]] && break
    sleep 5
  done
  [[ -n "$res" ]] || die "Збірка $job не з'явилася в Jenkins (./cicd.sh hooks)"
  cmd_log "$job"
  [[ "$res" == "SUCCESS" ]] && ok "Pipeline $job: $res" || die "Pipeline $job: $res"
}

# ---- перегляд ---------------------------------------------------------------
cmd_builds() {
  load_env
  title "Збірки Jenkins (job $REPO)"
  jenkins_api "/job/$REPO/api/json?tree=jobs[name,lastBuild[number,result,timestamp,duration]]" | json '
import datetime
for j in d["jobs"]:
    b = j["lastBuild"] or {}
    t = datetime.datetime.fromtimestamp(b.get("timestamp", 0) / 1000).strftime("%Y-%m-%d %H:%M:%S")
    print("%-8s #%-3s %-8s %s  %.0f c" % (j["name"], b.get("number", "-"), b.get("result"), t, b.get("duration", 0) / 1000))'
}

cmd_log() { # cmd_log [PR-N]
  load_env
  local job="${1:-}"
  if [[ -z "$job" ]]; then
    job="$(jenkins_api "/job/$REPO/api/json?tree=jobs[name]" \
      | json 'print(sorted((j["name"] for j in d["jobs"]), key=lambda n: int(n.split("-")[-1]))[-1])')"
  fi
  title "Лог pipeline $REPO/$job (останню збірку)"
  jenkins_api "/job/$REPO/job/$job/lastBuild/consoleText"
}

cmd_hooks() {
  load_env
  title "Webhook репозиторію $GITEA_ADMIN/$REPO"
  gitea_api GET "/repos/$GITEA_ADMIN/$REPO/hooks" | json '
for h in d:
    print("id=%s  type=%s  active=%s  events=%s  url=%s" % (h["id"], h["type"], h["active"], h["events"], h["config"]["url"]))'
  echo "Історія доставки: $GITEA_URL/$GITEA_ADMIN/$REPO/settings/hooks (відкрити webhook → Recent Deliveries)"
}

cmd_ps() { title "Запущені контейнери (docker ps)"; docker ps --format 'table {{.Names}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}'; }

cmd_creds() {
  load_env
  echo "Gitea:   $GITEA_URL      користувач $GITEA_ADMIN    пароль $GITEA_ADMIN_PASSWORD"
  echo "Jenkins: $JENKINS_URL      користувач $JENKINS_ADMIN    пароль $JENKINS_ADMIN_PASSWORD"
}

# ---- локально ---------------------------------------------------------------
cmd_test()  { need_docker; docker build -q -t ml-app:local . && docker run --rm ml-app:local pytest; }
cmd_serve() {
  need_docker; docker build -q -t ml-app:local .
  docker rm -f ml-app-local >/dev/null 2>&1 || true
  docker run -d --name ml-app-local -p 8000:8000 ml-app:local >/dev/null
  wait_url "http://localhost:8000/health" 15 && ok "http://localhost:8000/health"
}
cmd_down() { "${COMPOSE[@]}" down; ok "Стенд зупинено (дані у volume збережено)"; }

usage() { sed -n '3,23p' "$0" | sed 's/^# \{0,1\}//'; }

case "${1:-help}" in
  up)      cmd_up ;;
  repo)    cmd_repo ;;
  webhook) cmd_webhook ;;
  setup)   cmd_setup ;;
  pr)      shift; cmd_pr "$@" ;;
  builds)  cmd_builds ;;
  log)     shift; cmd_log "$@" ;;
  hooks)   cmd_hooks ;;
  ps)      cmd_ps ;;
  creds)   cmd_creds ;;
  test)    cmd_test ;;
  serve)   cmd_serve ;;
  down)    cmd_down ;;
  help|-h|--help) usage ;;
  *) usage; exit 1 ;;
esac
