#!/bin/bash
# Shows the end of a log and its error lines on the summary page of the run
report() {
  text="$(cat)"
  text="${text//'%'/'%25'}"
  text="${text//$'\r'/}"
  text="${text//$'\n'/'%0A'}"
  echo "::error title=$1::$text"
}

[ -f "$1" ] || exit 0
grep -nE "error:|Error:|FAILURE|What went wrong|\[E\]|Missing class|Exception" -A 6 "$1" | head -c 3500 | report "Errors"
tail -n 45 "$1" | tail -c 3500 | report "End of log"
