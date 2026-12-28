#!/usr/bin/env bash

calls_stub() {
  printf '%s\n' '#!/usr/bin/env bash' "printf '$2 %s\\n' \"\$*\" >>\"$3\"" >"$1/$2"
  chmod +x "$1/$2"
}
