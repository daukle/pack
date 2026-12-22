mkdir -p many
number=1000
while [ "$number" -lt 1300 ]; do
  echo "$number" >"many/a-file-whose-name-takes-its-room-on-a-command-line-$number.txt"
  number=$((number + 1))
done
