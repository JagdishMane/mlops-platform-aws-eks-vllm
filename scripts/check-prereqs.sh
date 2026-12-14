#!/usr/bin/env bash
# Checks that the workstation tools are installed and recent enough.
#   usage: check-prereqs.sh [--all]    (--all also checks later-phase tools)
# Exits non-zero if a required tool is missing or too old.
set -uo pipefail

all=0
[[ "${1:-}" == "--all" ]] && all=1
fail=0

ok()   { printf '  \033[32mOK\033[0m    %-14s %s\n' "$1" "$2"; }
bad()  { printf '  \033[31mFAIL\033[0m  %-14s %s\n' "$1" "$2"; fail=1; }
warn() { printf '  \033[33mSKIP\033[0m  %-14s %s\n' "$1" "$2"; }

# version_ge 1.10.2 1.10 -> true
version_ge() { [[ "$(printf '%s\n%s\n' "$2" "$1" | sort -V | head -n1)" == "$2" ]]; }

# check <name> <required|optional> <min-version or -> <command that prints a version>
check() {
  local name=$1 level=$2 min=$3 cmd=$4 out ver
  if ! command -v "$name" >/dev/null 2>&1; then
    [[ $level == required ]] && bad "$name" "not installed" || warn "$name" "not installed (optional)"
    return
  fi
  out=$(eval "$cmd" 2>/dev/null | head -n1)
  ver=$(grep -oE '[0-9]+\.[0-9]+(\.[0-9]+)?' <<<"$out" | head -n1)
  if [[ $min != - && -n $ver ]] && ! version_ge "$ver" "$min"; then
    [[ $level == required ]] && bad "$name" "$ver (need >= $min)" || warn "$name" "$ver (want >= $min)"
  else
    ok "$name" "${ver:-$out}"
  fi
}

echo "== Environment"
if grep -qi microsoft /proc/version 2>/dev/null; then
  ok "wsl" "$(. /etc/os-release && echo "$PRETTY_NAME")"
  case "$PWD" in
    /mnt/[a-z]/*) bad "location" "repo is on a Windows drive ($PWD); clone it under ~/src" ;;
    *)            ok  "location" "$PWD" ;;
  esac
else
  ok "os" "$(uname -s) $(uname -r)"
fi
if command -v git >/dev/null 2>&1; then
  crlf=$(git config --get core.autocrlf || echo unset)
  [[ $crlf == true ]] && bad "autocrlf" "core.autocrlf=true breaks shell scripts; run: git config --global core.autocrlf input" \
                      || ok "autocrlf" "$crlf"
fi

echo "== Required"
check make      required -     "make --version"
check bash      required 4.0   "bash --version"
check git       required -     "git --version"
check curl      required -     "curl --version"
check unzip     required -     "unzip -v"
check jq        required -     "jq --version"
check python3   required 3.11  "python3 --version"
check aws       required 2.0   "aws --version"
check terraform required 1.10  "terraform version"
check kubectl   required 1.34  "kubectl version --client"
check helm      required 3.0   "helm version --short"
check kind      required -     "kind version"
python3 -c 'import venv, ensurepip' 2>/dev/null && ok "python3-venv" "available" || bad "python3-venv" "missing; sudo apt install python3-venv python3-pip"
if ! command -v docker >/dev/null 2>&1; then
  bad "docker" "not found; install Docker Desktop and enable WSL integration for this distro"
elif dv=$(docker version --format '{{.Server.Version}}' 2>/dev/null) && [[ -n $dv ]]; then
  ok "docker" "engine $dv"
else
  bad "docker" "CLI found but the engine is not reachable; start Docker Desktop"
fi

echo "== Optional"
check eksctl    optional -     "eksctl version"
check k9s       optional -     "k9s version --short"
check tflint    optional -     "tflint --version"

if (( all )); then
  echo "== Later phases"
  check velero  optional -     "velero version --client-only"
  check psql    optional 16    "psql --version"
  check mc      optional -     "mc --version"
  check k6      optional -     "k6 version"
  if [[ -x .venv/bin/python ]]; then
    for m in mlflow sklearn fairlearn; do
      v=$(.venv/bin/python -c "import $m; print($m.__version__)" 2>/dev/null) \
        && ok "py:$m" "$v" || warn "py:$m" "not in .venv"
    done
  else
    warn ".venv" "not created (python3 -m venv .venv)"
  fi
fi

echo
if (( fail )); then echo "Some required checks failed."; exit 1; fi
echo "All required tools are ready."
