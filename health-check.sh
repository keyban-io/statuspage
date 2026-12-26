#!/bin/bash
set -euo pipefail

# By default do not commit health-check results. To enable committing pass --commit
# on the command-line or set the COMMIT environment variable to "true".
# We still disable commits when the git origin is the upstream statsig-io/statuspage repo.
commit=false

# Check for help argument first
if [[ "${1:-}" == "--help" ]] || [[ "${1:-}" == "-h" ]]; then
  show_help
  exit 0
fi

# Enable commit if user passed --commit or COMMIT=true
if [[ "${1:-}" == "--commit" ]] || [[ "${COMMIT:-}" == "true" ]]; then
  commit=true
fi
origin=$(git remote get-url origin 2>/dev/null || true)
if [[ $origin == *statsig-io/statuspage* ]]
then
  commit=false
fi

KEYSARRAY=()
URLSARRAY=()

urlsConfig="./urls.cfg"
echo "Reading $urlsConfig"
while read -r line
do
  echo "  $line"
  IFS='=' read -ra TOKENS <<< "$line"
  KEYSARRAY+=(${TOKENS[0]})
  URLSARRAY+=(${TOKENS[1]})
done < "$urlsConfig"

echo "***********************"
echo "Starting health checks with ${#KEYSARRAY[@]} configs:"

mkdir -p logs

for (( index=0; index < ${#KEYSARRAY[@]}; index++))
do
  key="${KEYSARRAY[index]}"
  url="${URLSARRAY[index]}"
  echo "  $key=$url"

  for i in 1 2 3 4; 
  do
    response=$(curl --write-out '%{http_code}' --silent --output /dev/null $url -H 'accept: text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,image/apng,*/*;q=0.8,application/signed-exchange;v=b3;q=0.7' || true)
    if [ "$response" = "200" ] || [ "$response" = "202" ] || [ "$response" = "301" ] || [ "$response" = "302" ] || [ "$response" = "307" ]; then
      result="success"
    else
      result="failed"
    fi
    if [ "$result" = "success" ]; then
      break
    fi
    sleep 5
  done
  dateTime=$(date +'%Y-%m-%d %H:%M')
  if [[ $commit == true ]]
  then
    echo $dateTime, $result >> "logs/${key}_report.log"
    # By default we keep 3000 last log entries (~30 days at the real GitHub cron cadence).  Feel free to modify this to meet your needs.
    echo "$(tail -3000 logs/${key}_report.log)" > "logs/${key}_report.log"
  else
    echo "    $dateTime, $result"
  fi
done

if [[ $commit == true ]]
then
  git config --global user.name 'Keyban'
  git config --global user.email 'it@keyban.io'
  git add -A --force logs/
  git commit -am '[Automated] Update Health Check Logs'
  git push
fi