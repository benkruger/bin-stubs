#!/usr/bin/env bash

rust_offline() {
  local script="$1" stubs="$WORK/offline-cargo" app="$WORK/offline-app"
  say "Rust's bin/$script never reaches the network"
  mkdir -p "$stubs"
  git init -q "$app"
  give_bin rust "$app"
  cat >"$stubs/cargo" <<'EOF'
#!/usr/bin/env bash
printf 'CARGO_NET_OFFLINE=%s\n' "${CARGO_NET_OFFLINE:-}"
EOF
  chmod +x "$stubs/cargo"
  run_log env -u CARGO_NET_OFFLINE CI=1 PATH="$stubs:$PATH" "$app/bin/$script"
  grep -qx "CARGO_NET_OFFLINE=true" "${LAST_LOG}" || die "Rust bin/$script let cargo reach the network"
  ! grep -qx "CARGO_NET_OFFLINE=" "${LAST_LOG}" || die "Rust bin/$script ran cargo online"
}
