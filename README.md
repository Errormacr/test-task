# DevOps-тестовое

Ansible настраивает Ubuntu 24.04, устанавливает Docker Engine и разворачивает 11 сервисов через Docker Compose. Два виртуальных хоста обслуживают отдельные контейнеры PHP-FPM 7.2.34. Nginx и PHP собраны из исходников на Alpine Linux. Nginx публикует HTTP и проксирует приложения, Grafana и Prometheus. Остальные порты доступны внутри выделенной bridge-сети `172.30.90.0/24` со статическим IP каждого сервиса.

## Развёртывание

Нужна чистая Ubuntu Server 24.04 с SSH-доступом и `sudo`, свободным TCP-портом 80 и доступом в Интернет для установки пакетов и сборки образов. Для демонстрации подойдут 2 vCPU, 4 ГБ RAM и 20 ГБ диска. Подсеть стенда должна быть свободна на целевой ВМ. Для управления можно использовать Linux, macOS или WSL с Python и Ansible.

```bash
python3 -m venv ~/devops-demo-venv
source ~/devops-demo-venv/bin/activate
python -m pip install 'ansible-core>=2.19,<2.21'
ansible-galaxy collection install -r ansible/requirements.yml
cp ansible/inventory.example.ini ansible/inventory.ini
# Укажите IP ВМ и SSH-пользователя в ansible/inventory.ini.
ansible-playbook -i ansible/inventory.ini ansible/deploy.yml
```

Для запроса пароля `sudo` добавьте `-K`. По умолчанию Nginx слушает IP основного интерфейса ВМ. Для конкретного адреса задайте `-e stack_bind_ip=192.0.2.10` с адресом интерфейса вашей ВМ.

Добавьте на машине, с которой будете проверять стенд, строку в `/etc/hosts` или `C:\Windows\System32\drivers\etc\hosts`. Подставьте реальный IP ВМ.

```text
192.0.2.10 first.tst second.tst grafana.tst prometheus.tst
```

| Адрес | Что проверить |
|---|---|
| <http://first.tst/> | Имя `first.tst` и время выполнения PHP |
| <http://second.tst/> | Имя `second.tst` и время выполнения PHP |
| <http://grafana.tst/> | Дашборды `Infrastructure metrics` и `Nginx access logs` |
| <http://prometheus.tst/targets> | Цели Prometheus и четырёх экспортёров |

Генерируемые пароли хранятся на ВМ в `/opt/devops-demo/.env` с правами `0600`. Для Grafana имя пользователя `admin`. Получить начальный пароль на ВМ можно командой `sudo sed -n 's/^GRAFANA_ADMIN_PASSWORD=//p' /opt/devops-demo/.env`. Учётные записи MySQL и начальный пароль Grafana инициализируются при первом запуске с пустыми томами. Сохраняйте файл секретов вместе с томами при переносе стенда.

## Проверка

Ansible копирует скрипт проверки на ВМ. Запустите его там из любого каталога, заменив `192.0.2.10` адресом интерфейса, на котором слушает Nginx. Скрипт отправляет HTTP-запросы с заголовками `Host`, поэтому запись в `hosts` ему не нужна.

```bash
sudo python3 /opt/devops-demo/scripts/smoke.py 192.0.2.10
```

Скрипт проверяет ответы обоих PHP-бэкендов, метрики четырёх экспортёров, подключение Grafana к Prometheus и доставку двух свежих запросов через Fluentd в MySQL. Он выполняет запросы обеих панелей дашборда логов и проверяет наличие записей с временем бэкенда и рядов по двум хостам. Workflow `.github/workflows/smoke.yml` выполняет развёртывание и эту проверку на Ubuntu 24.04.

На ВМ состояние сервисов и ошибки можно проверить из каталога проекта.

```bash
cd /opt/devops-demo
sudo docker compose ps
sudo docker compose logs --tail=100 fluentd mysql
```

## Файлы и данные

- `ansible/` содержит playbook, пример inventory и требования к коллекциям. Compose и файлы сборки устанавливаются в `/opt/devops-demo`.
- `stack/config/` содержит конфигурации сервисов. На ВМ они находятся в `/srv/<сервис>/conf`. Контент обоих PHP-бэкендов находится в `/srv/www/html`.
- Nginx пишет JSON access log и error log в `/srv/nginx/logs`. PHP-FPM пишет журналы каждого бэкенда в `/srv/php/{first,second}/logs`. MySQL пишет журнал ошибок в `/srv/mysql/logs`.
- Fluentd читает `access.log`, сохраняет позицию и буфер в именованном томе и пишет в `nginx_logs.access_log`. Уникальный `request_id` защищает от дубликатов при повторной отправке. `vhost` служит измерением для графика, `logged_at` хранит время события в UTC. Запросы без бэкенда имеют `upstream_time = NULL`.
- Grafana автоматически подключает Prometheus и MySQL. Отдельный дашборд логов показывает последние 100 записей и поминутное количество запросов по двум виртуальным хостам.

## Хранение журналов

На ВМ `logrotate.timer` ежедневно проверяет журналы Nginx, обоих PHP-FPM и MySQL по правилам `/etc/logrotate.d/devops-demo`. Для каждого непустого файла сохраняются до 7 архивов. Сжатие начинается со следующей ротации. Nginx и PHP-FPM переоткрывают файлы по сигналу `USR1`, MySQL выполняет `FLUSH ERROR LOGS`.

Ansible создаёт событие MySQL `nginx_logs.expire_access_log` и при повторном развёртывании с существующим томом. Каждую минуту оно удаляет до 10 000 самых старых записей старше 30 дней по UTC. Состояние можно проверить на ВМ.

```bash
systemctl list-timers logrotate.timer
sudo logrotate --debug /etc/logrotate.d/devops-demo
cd /opt/devops-demo
sudo docker compose exec -T mysql sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysql -uroot -e "SHOW EVENTS FROM nginx_logs"'
```

## Ограничения стенда

Стенд рассчитан на изолированную ВМ. PHP 7.2 требуется по условию и завершил жизненный цикл. HTTP используется для локальной проверки. Встроенный GeoIP-модуль Nginx использует архивный формат `GeoIP.dat`. Для частного IP код страны обычно отсутствует, а точность для публичных IP ограничена давностью базы. [Модуль GeoIP](https://nginx.org/en/docs/http/ngx_http_geoip_module.html) · [Пакет базы](https://packages.debian.org/trixie/all/geoip-database/download) · [Установка Docker Engine](https://docs.docker.com/engine/install/ubuntu/)
