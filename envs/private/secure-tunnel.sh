#!/usr/bin/env bash
set -euo pipefail

GREEN='\033[0;32m'
RED='\033[0;31m'
NC='\033[0m' # No Color

preflight_ssh() {
  local user="${1:?}"; local host="${2:?}"
  # Run a non-interactive SSH probe that preserves normal SSH stderr output
  # and fails fast without prompting for passwords.
  ssh -o BatchMode=yes -o NumberOfPasswordPrompts=0 \
      -o ConnectTimeout=5 -o StrictHostKeyChecking=accept-new \
      -o UserKnownHostsFile="$HOME/.ssh/known_hosts" \
      "${user}@${host}" 'true' </dev/null || return $?
  return 0
}

# Interactive kubectl shell via bastion SOCKS proxy.
# - Starts ssh -D (SOCKS) to the bastion
# - Opens an interactive subshell where only kubectl is proxied (alias)
# - Exports KUBECONFIG=./kubeconfig for convenience
# - Cleans up tunnel and temp files on exit
#
# Usage:
#   BASTION=<ip> USER=<ubuntu|opc> ./secure-tunnel.sh
#   or ./secure-tunnel.sh <USER>@<BASTION_IP>


SOCKS_PORT="1080"
USER="${USER:-ubuntu}"
BASTION="${BASTION:-}"
KUBECONFIG_PATH="${KUBECONFIG_PATH:-$PWD/kubeconfig}"
SSH_PID=""  # set after tunnel starts

# have we been passed arguments?
if [[ $# -gt 0 ]]; then
  # If the first argument looks like a user@host, use it
  if [[ "$1" =~ ^([^@]+)@([0-9a-zA-Z.]+)$ ]]; then
    USER="${BASH_REMATCH[1]}"
    BASTION="${BASH_REMATCH[2]}"
  elif [[ "$1" =~ ^([0-9a-zA-Z.]+)$ ]]; then
    BASTION="$1"
  else
    echo "Usage: $0 <USER>@<BASTION_IP> or set BASTION=<ip> USER=<ubuntu|opc>"
    exit 1
  fi
fi

if [[ -z "$BASTION" ]]; then
  echo "Error: BASTION IP not set and could not be discovered."
  echo "Usage: $0 <USER>@<BASTION_IP> or set BASTION=<ip> USER=<ubuntu|opc>"
  exit 1
fi

preflight_ssh "${USER}" "${BASTION}" || exit 1

# Start SOCKS tunnel (ensure host key non-interactive on first connect)
ssh -o ExitOnForwardFailure=yes \
    -o ServerAliveInterval=30 -o ServerAliveCountMax=3 \
    -o StrictHostKeyChecking=accept-new \
    -o UserKnownHostsFile="$HOME/.ssh/known_hosts" \
    -N -D "${SOCKS_PORT}" "${USER}@${BASTION}" >/tmp/ssh-tunnel.log 2>&1 &
SSH_PID=$!

cleanup() {
  # Kill the ssh tunnel if running
  if [[ -n "${SSH_PID}" ]] && ps -p "${SSH_PID}" >/dev/null 2>&1; then
    kill "${SSH_PID}" >/dev/null 2>&1 || true
    wait "${SSH_PID}" 2>/dev/null || true
  fi
  # Remove temp rc dir if created
  [[ -n "${TMP_SHELL_DIR:-}" && -d "$TMP_SHELL_DIR" ]] && rm -rf "$TMP_SHELL_DIR"
}
trap cleanup EXIT

# Wait briefly for SOCKS port to be ready (use nc if present)
if command -v nc >/dev/null 2>&1; then
  for _ in {1..50}; do
    if nc -z 127.0.0.1 "$SOCKS_PORT" >/dev/null 2>&1; then break; fi
    sleep 0.1
  done
else
  sleep 1
fi

# Prepare a temporary shell RC that scopes proxy to kubectl only
TMP_SHELL_DIR="$(mktemp -d)"
PROXY_URL="socks5h://127.0.0.1:${SOCKS_PORT}"
PS_PREFIX="(k8s-bastion) ${PS1:-}"

# If the tunnel died early, surface the SSH error details and exit
if ! ps -p "${SSH_PID}" >/dev/null 2>&1; then
  echo -e "${RED}ssh tunnel failed to start. Details:${NC}" >&2
  [[ -f /tmp/ssh-tunnel.log ]] && tail -n +1 /tmp/ssh-tunnel.log >&2 || true
  exit 1
fi

echo -e "${GREEN}starting a shell with kubectl proxying enabled...${NC}"
echo -e "setting up environment variables...${NC}"
echo "HTTPS_PROXY=${PROXY_URL} ALL_PROXY=${PROXY_URL} NO_PROXY=127.0.0.1,localhost"
echo "once you are in the shell, you can use kubectl (and other commands) as if you were directly connected to the cluster."
echo
echo -e "run '${RED}exit${NC}' to close the shell and terminate the proxy."

if [[ "${SHELL:-}" =~ zsh$ ]]; then
  # Create a temp .zshrc that sources user's .zshrc then adds alias
  {
    echo '[[ -f ~/.zshrc ]] && source ~/.zshrc'
    echo "export KUBECONFIG='${KUBECONFIG_PATH}'"
    echo "export HTTPS_PROXY=${PROXY_URL} ALL_PROXY=${PROXY_URL} NO_PROXY=127.0.0.1,localhost"
    echo 'export PS1="'"${PS_PREFIX}"'"'
  } >| "$TMP_SHELL_DIR"/.zshrc

  # Launch a true interactive zsh using this temp rc (ZDOTDIR); do NOT exec so trap runs on return
  ZDOTDIR="$TMP_SHELL_DIR" zsh -i
elif [[ "${SHELL:-}" =~ bash$ ]]; then
  # Create a temp .bashrc that sources user's .bashrc then adds alias
  {
    echo '[[ -f ~/.bashrc ]] && source ~/.bashrc'
    echo "export KUBECONFIG='${KUBECONFIG_PATH}'"
    echo "alias kubectl='HTTPS_PROXY=${PROXY_URL} ALL_PROXY=${PROXY_URL} NO_PROXY=127.0.0.1,localhost kubectl'"
    echo 'export PS1="'"${PS_PREFIX}"'"'
  } >| "$TMP_SHELL_DIR"/.bashrc

  # Launch a true interactive bash using this temp rc; do NOT exec so trap runs on return
  bash --rcfile "$TMP_SHELL_DIR/.bashrc" -i
else
  # Fallback to bash if SHELL is unset or not bash/zsh
  {
    echo "export KUBECONFIG='${KUBECONFIG_PATH}'"
    echo "alias kubectl='HTTPS_PROXY=${PROXY_URL} ALL_PROXY=${PROXY_URL} NO_PROXY=127.0.0.1,localhost kubectl'"
    echo 'export PS1="'"${PS_PREFIX}"'"'
  } >| "$TMP_SHELL_DIR"/.bashrc
  bash --rcfile "$TMP_SHELL_DIR/.bashrc" -i
fi

# When the subshell exits, the script reaches here and trap will clean up the tunnel
exit 0