_gh_activity_completions() {
    local cur opts word
    COMPREPLY=()
    cur="${COMP_WORDS[COMP_CWORD]}"
    opts="daily weekly monthly"

    if [[ ${cur} == -* ]] ; then
        return 0
    fi

    while IFS= read -r word; do
        COMPREPLY+=("$word")
    done < <(compgen -W "${opts}" -- "${cur}")
    return 0
}
complete -F _gh_activity_completions gh-activity
