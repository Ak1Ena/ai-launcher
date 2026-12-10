# Runs a saved launch command: `bash -c "$(<run.sh)" ai <command> [args]`. Shared with the TUI (embedded).
# A command bash cannot find is likely an alias or function from the user's shell rc, so that shell runs it.
# Only the first word is resolved: if bash finds it, a later alias (after `|` or `&&`) is not; if not, your rc loads first.
c=$1; shift
w=
set -f
for w in $c; do [[ $w =~ ^[A-Za-z_][A-Za-z0-9_]*= ]] || break; w=; done
set +f
case $w in
  ''|*[\"\'\\\$\`\(/]*) ;;  # not a name an alias could have
  *) if ! command -v -- "$w" >/dev/null 2>&1; then
       case $(uname -s) in
         MINGW*|MSYS*|CYGWIN*) ;;
         *) case ${SHELL##*/} in
              zsh|bash)
                p=  # an rc that prepends to PATH must not get ahead of the plugin wrap shim
                if [ -n "${AI_WRAP_ENTRY+x}" ]; then
                  case ${PATH%%:*} in */shim) p="PATH=$(printf %q "${PATH%%:*}"):\$PATH; " ;; esac
                fi
                exec "$SHELL" -ic "$p$c"' "$@"' ai "$@" ;;
            esac ;;
       esac
     fi ;;
esac
exec bash -c "$c"' "$@"' ai "$@"
