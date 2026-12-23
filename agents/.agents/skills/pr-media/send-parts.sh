#!/usr/bin/env bash
# Send a file to the PR media app: send-parts.sh <file> <url> <ticket>
# Prints the file's size, which the app's attach tool asks for.
set -euo pipefail
file=$1 url=$2 ticket=$3
parts=$(mktemp -d)
trap 'rm -rf "$parts"' EXIT

split -b 1M -d -a 3 "$file" "$parts/"
number=0
for part in "$parts"/*; do
  curl -fsS --retry 3 -o /dev/null -H "x-ticket: $ticket" -H "x-part: $number" \
    -H 'Content-Type: application/octet-stream' --data-binary "@$part" "$url"
  number=$((number + 1))
done
wc -c < "$file"
