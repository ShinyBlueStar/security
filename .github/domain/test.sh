#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
d=.domain-cache
o=$(mktemp -d)
trap 'rm -rf "$o"' EXIT
mkdir -p "$d" "$o/classes" "$o/tests"
cp=
while read -r digest path; do
  jar="$d/${path##*/}"
  if [[ ! -f "$jar" ]]; then
    curl -fsSL --retry 2 "https://repo.maven.apache.org/maven2/$path" -o "$o/download" ||
      curl -fsSL --retry 2 "https://maven-central.storage-download.googleapis.com/maven2/$path" -o "$o/download"
    mv "$o/download" "$jar"
  fi
  echo "$digest  $jar" | shasum -a 256 -c - >/dev/null
  cp="${cp:+$cp:}$jar"
done < .github/domain/jars.lock

# Only the unused import in Card depends on the private domain library.
cp -R vault-domain/vault-application-service/src/main/java "$o/src"
card="$o/src/com/sample/system/vault/service/domain/entity/Card.java"
sed '/^import .*\.BaseEntity;$/d' "$card" > "$o/Card.java"
mv "$o/Card.java" "$card"
find vault-domain/vault-domain-core/src/main/java "$o/src" -name '*.java' > "$o/main"
find vault-domain/*/src/test/java -name '*.java' > "$o/test"
javac -g -encoding UTF-8 -proc:full -cp "$cp" -d "$o/classes" @"$o/main"
javac -g -encoding UTF-8 -proc:none -cp "$cp:$o/classes" -d "$o/tests" @"$o/test"
java -javaagent:$d/byte-buddy-agent-1.17.6.jar \
  -javaagent:$d/org.jacoco.agent-0.8.14-runtime.jar=destfile=$o/data.exec,append=false,includes=com.sample.* \
  -cp "$cp:$o/classes:$o/tests" org.junit.platform.console.ConsoleLauncher execute \
  --scan-class-path="$o/tests" --fail-if-no-tests --details=summary
mkdir -p domain-coverage
java -jar "$d/org.jacoco.cli-0.8.14-nodeps.jar" report "$o/data.exec" --classfiles "$o/classes" \
  --html domain-coverage --xml domain-coverage/coverage.xml
