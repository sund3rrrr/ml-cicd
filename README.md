# ml-app — CI/CD для ML-застосунку (ЛР-4)

Практичний проект № 4 «Організація CI/CD/CT Pipeline», дисципліна «Адміністрування Unix-подібних ОС».
Виконано середній рівень (75–89): GitHub Actions + локальні Gitea та Jenkins у контейнерах.

**Застосунок:** HTTP API, що визначає сорт вина (0, 1, 2) за 13 показниками хімічного аналізу.
Модель — `StandardScaler + RandomForestClassifier` (scikit-learn), датасет UCI Wine.

```
 pull request ──► GitHub ──► GitHub Actions (.github/workflows/ci.yaml)
                                build image → pytest → metrics → smoke test API

 pull request ──► Gitea ──webhook──► Jenkins Multibranch Pipeline (Jenkinsfile)
   (localhost:3000)   pull_request     (localhost:8080)
                                       Info → Build → Test (JUnit) → Model check
                                       статус збірки ──► назад у pull request Gitea
```

## Структура

| Файл | Призначення |
|---|---|
| `app/model.py` | навчання, збереження і завантаження моделі |
| `app/train.py` | навчання з командного рядка: `python train.py --out /model` |
| `app/service.py` | Flask API: `/health`, `/features`, `/predict` |
| `tests/` | 12 тестів pytest (модель і API) |
| `Dockerfile` | образ застосунку (тести і модель всередині) |
| `.github/workflows/ci.yaml` | GitHub Actions: CI на pull request |
| `Jenkinsfile` | Jenkins Pipeline: CI на pull request у Gitea |
| `infra/docker-compose.yml` | Gitea + Jenkins у контейнерах |
| `infra/jenkins/Dockerfile` | Jenkins + Docker CLI + плагіни |
| `infra/jenkins/casc.yaml` | Configuration as Code: користувач, токен, сервер Gitea, job |
| `infra/jenkins/plugins.txt` | список плагінів Jenkins |
| `cicd.sh` | керування стендом |

## Швидкий старт

Потрібні Docker (Docker Desktop) і bash (Linux / macOS / Git Bash).

```bash
./cicd.sh setup        # Gitea + Jenkins, користувач і токен, репозиторій у Gitea, webhook
./cicd.sh pr "Опис"    # гілка зі зміною + pull request → webhook → Jenkins pipeline
./cicd.sh builds       # результати збірок
./cicd.sh log PR-1     # лог pipeline
./cicd.sh hooks        # webhook репозиторію
./cicd.sh ps           # запущені контейнери
./cicd.sh creds        # адреси та паролі (згенеровані у infra/.env)
./cicd.sh down         # зупинити стенд
```

Без стенду: `./cicd.sh test` (образ + тести), `./cicd.sh serve` (API на http://localhost:8000).

## API

```bash
curl localhost:8000/health
curl -X POST localhost:8000/predict -H 'Content-Type: application/json' -d '{
  "alcohol": 13.9, "malic_acid": 1.9, "ash": 2.5, "alcalinity_of_ash": 16.5,
  "magnesium": 108, "total_phenols": 2.9, "flavanoids": 3.1, "nonflavanoid_phenols": 0.28,
  "proanthocyanins": 2.0, "color_intensity": 5.8, "hue": 1.05,
  "od280/od315_of_diluted_wines": 3.2, "proline": 1150}'
# {"predictions":[{"confidence":1.0,"sort":0}]}
```

## Як працює хук

1. `cicd.sh up` створює в Gitea користувача `mlops` і токен доступу; токен потрапляє в `infra/.env`,
   звідти — в облікові дані Jenkins (`casc.yaml`, credential `gitea-creds`).
2. `casc.yaml` створює Multibranch Pipeline `ml-app` з джерелом Gitea і лише виявленням pull request'ів.
3. `cicd.sh webhook` додає в репозиторій webhook типу Gitea: подія Pull Request →
   `http://jenkins:8080/gitea-webhook/post` (ім'я `jenkins` — DNS мережі docker compose;
   `GITEA__webhook__ALLOWED_HOST_LIST=*` дозволяє Gitea слати запити на локальні адреси).
4. Pull request → Gitea надсилає подію → Jenkins створює job `PR-N`, бере Jenkinsfile з pull request'у
   і запускає pipeline → після завершення повертає статус у pull request.

Запуск Jenkins від root із доступом до `docker.sock` — лише для навчального стенду.
