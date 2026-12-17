#!/usr/bin/env bash
set -uo pipefail

PASS=0
FAIL=0

check() {
    local desc="$1" expected="$2" actual="$3"

    if [[ "$actual" == "$expected" ]]; then
        echo "[OK] $desc"
        ((PASS++))
    else
        echo "[FAIL] $desc (ожидалось: $expected, получено: $actual)"
        ((FAIL++))
    fi
}

echo "Аудит конфигурации: $(hostname -f), $(date '+%Y-%m-%d %H:%M')"

echo "[1] Служба SSH"

SSH_CONFIG=$(sudo sshd -T)

check "Вход root запрещён" "no" \
    "$(echo "$SSH_CONFIG" | awk '/^permitrootlogin /{print $2}')"

check "Парольная аутентификация отключена" "no" \
    "$(echo "$SSH_CONFIG" | awk '/^passwordauthentication /{print $2}')"

# TODO 1 — проверка нестандартного порта
PORT=$(echo "$SSH_CONFIG" | awk '/^port /{print $2}')

if [[ -n "$PORT" && "$PORT" != 22 ]]; then
    check "Нестандартный порт SSH" "yes" "yes"
else
    check "Нестандартный порт SSH" "yes" "no"
fi

# TODO 2 — количество попыток авторизации
check "MaxAuthTries равно 3" "3" \
    "$(echo "$SSH_CONFIG" | awk '/^maxauthtries /{print $2}')"

echo "[2] Межсетевой экран"

UFW_STATUS=$(sudo env LC_ALL=C ufw status verbose)

check "Межсетевой экран активен" "active" \
    "$(echo "$UFW_STATUS" | awk '/^Status:/{print $2}')"

# TODO 3 — политика входящего трафика
check "Входящий трафик запрещён" "deny" \
    "$(echo "$UFW_STATUS" | awk '/^Default:/{print $2}')"

echo "[3] Учётные записи"

awk -F: '$3>=1000 && $3<65534 {
    printf "    %s (uid=%s)\n",$1,$3
}' /etc/passwd


echo "[4] Docker и Nginx"

check "Docker активен" "active"     "$(systemctl is-active docker)"

check "Nginx активен" "active"     "$(systemctl is-active nginx)"

check "Конфигурация Nginx корректна" "yes"     "$(sudo nginx -t >/dev/null 2>&1 && echo yes || echo no)"

check "Приложение доступно" "200"     "$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:5000/health)"

check "HTTPS-прокси работает" "200"     "$(curl --cacert /etc/ssl/certs/devops.crt -s -o /dev/null -w '%{http_code}' https://devops.local/app/health)"

echo "[6] Контрольная работа № 2"

check "Redis healthy" "healthy" \
    "$(docker inspect -f '{{.State.Health.Status}}' kr2-redis-1)"

check "Порт приложения только на localhost" "127.0.0.1:8003" \
    "$(docker port kr2-app-1 8003/tcp)"

check "Права файла .env" "600" \
    "$(stat -c '%a' ~/kr2/.env)"

check "Сертификат действителен ещё 30 дней" "yes" \
    "$(openssl x509 -checkend 2592000 -noout -in /etc/ssl/certs/kr2.crt >/dev/null 2>&1 && echo yes || echo no)"

check "Конфигурация Nginx kr2 активирована" "yes" \
    "$(test -L /etc/nginx/sites-enabled/kr2 && test -f /etc/nginx/sites-enabled/kr2 && echo yes || echo no)"

echo "Пройдено: $PASS, не пройдено: $FAIL"

[[ $FAIL -eq 0 ]] && exit 0 || exit 1
