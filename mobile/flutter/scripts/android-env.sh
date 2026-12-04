#!/usr/bin/env bash
# 给本工程隔离用户级 Gradle 初始化脚本，仍复用本机依赖与 wrapper 缓存。
export JAVA_HOME="${JAVA_HOME:-$(/usr/libexec/java_home -v 21)}"
if [[ -z "${GRADLE_USER_HOME:-}" && -f "$HOME/.gradle/init.gradle" ]]; then
  flutter_gradle_home="$PWD/android/.gradle/hellotime-user-home"
  mkdir -p "$flutter_gradle_home"
  for entry in caches wrapper jdks; do
    if [[ -d "$HOME/.gradle/$entry" && ! -e "$flutter_gradle_home/$entry" && ! -L "$flutter_gradle_home/$entry" ]]; then
      ln -s "$HOME/.gradle/$entry" "$flutter_gradle_home/$entry"
    fi
  done
  export GRADLE_USER_HOME="$flutter_gradle_home"
fi
