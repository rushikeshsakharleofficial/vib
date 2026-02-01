# bash completion for vib

_vib() {
    local cur prev opts
    COMPREPLY=()
    cur="${COMP_WORDS[COMP_CWORD]}"
    prev="${COMP_WORDS[COMP_CWORD-1]}"

    opts="--backup-dir --editor --no-edit --list --version -h"

    case "${prev}" in
        --editor)
            COMPREPLY=( $(compgen -W "vim nano vi emacs" -- "${cur}") )
            return 0
            ;;
    esac

    if [[ "${cur}" == -* ]]; then
        COMPREPLY=( $(compgen -W "${opts}" -- "${cur}") )
        return 0
    fi
}

complete -o default -o bashdefault -F _vib vib
