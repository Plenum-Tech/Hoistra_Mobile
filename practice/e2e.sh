#!/bin/zsh
# Whole days of work, tapped through the real app against real practice servers. Each file of app/test/e2e gets a server and a throwaway database of its own
# (cmms_phone_test_9x, ports from 8741), so all run at the same time and the practice company of practice/server.sh stays as it is.
#   practice/e2e.sh             all of them
#   practice/e2e.sh day signal  only these
#   OUT=/some/folder            keeps the pictures that the stories take
here=${0:a:h:h}; app=$here/app; cd $app
export JAVA_HOME=${JAVA_HOME:-$HOME/development/jdk/Contents/Home} PATH=$HOME/development/flutter/bin:$PATH CI=true
want=($@); [[ -z $want ]] && want=(${${(f)"$(ls test/e2e)"}:#phone.dart}) && want=(${want%.dart})
at() { PRACTICE_PORT=$((8740+$1)) PRACTICE_DB=cmms_phone_test_9$1 $here/practice/server.sh $2 }
export SERVERS=
$here/practice/db.sh start >/dev/null
for i in {1..$#want}; do SERVERS="$SERVERS $want[$i]=$((8740+i))"; ( at $i stop; at $i fresh && at $i start ) >/dev/null & done; wait
flutter test --no-pub -j 5 test/e2e/${^want}.dart; bad=$?
for i in {1..$#want}; do at $i stop >/dev/null; rm -rf $here/.data/cmms_phone_test_9$i; done
exit $bad
