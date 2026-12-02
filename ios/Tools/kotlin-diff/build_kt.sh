#!/bin/zsh
set -e
S=${0:A:h}
CP=$(cat $S/kotlinc.cp); STD=$(cat $S/stdlib.path); REFL=$(cat $S/reflect.path)
rm -rf $S/out/classes && mkdir -p $S/out/classes
java -cp "$CP" org.jetbrains.kotlin.cli.jvm.K2JVMCompiler -no-stdlib -no-reflect -nowarn -jvm-target 17 -cp "$STD:$REFL" -d $S/out/classes \
  $S/kt/stub/BuildConfig.kt $S/kt/Harness.kt $S/kt/Manual.kt $S/../../../app/src/main/java/com/example/kept/core/domain/*.kt
