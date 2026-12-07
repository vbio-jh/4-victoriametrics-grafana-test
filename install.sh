#!/bin/bash
set -e

# 1. Скачиваем и устанавливаем бинарный файл Node Exporter
gh release download v1.8.2 -R prometheus/node_exporter -p "*linux-amd64.tar.gz"
tar -xzf node_exporter-*.linux-amd64.tar.gz
sudo mv node_exporter-*.linux-amd64/node_exporter /usr/local/bin/
rm -rf node_exporter-*

# 2. Скачиваем и устанавливаем бинарный файл VictoriaMetrics Single-node
gh release download v1.110.0 -R VictoriaMetrics/VictoriaMetrics -p "victoria-metrics-linux-amd64-v*.tar.gz"
tar -xzf victoria-metrics-linux-amd64-*.tar.gz
sudo mv victoria-metrics-prod /usr/local/bin/
rm -rf victoria-metrics-linux-amd64-*

# 3. Запускаем Node Exporter (порт 9100) и VictoriaMetrics (порт 8428 со scrape.yml)
nohup /usr/local/bin/node_exporter > /tmp/node_exporter.log 2>&1 &
nohup /usr/local/bin/victoria-metrics-prod -promscrape.config=scrape.yml -storageDataPath=/tmp/vm-data > /tmp/vm.log 2>&1 &

# 4. Запускаем Grafana (порт 3000)
docker run -d --name grafana --network host grafana/grafana-oss:latest
