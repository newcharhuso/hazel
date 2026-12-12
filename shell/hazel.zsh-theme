# Hazel's oh-my-zsh prompt, drawn for the theme in use (Settings → Look), as greet.sh draws the opening view.
# The settings are looked at before each prompt (only re-read when they change), so open terminals follow a
# theme change. Install: ln -s ~/.local/share/hazel/shell/hazel.zsh-theme ~/.oh-my-zsh/custom/themes/
# and ZSH_THEME="hazel". Colours are the terminal's 16, which follow the theme when kitty does.
zmodload -F zsh/stat b:zstat 2>/dev/null
autoload -Uz add-zsh-hook
typeset -ga _hazel_files=("${XDG_STATE_HOME:-$HOME/.local/state}/hazel/settings.json" "${XDG_CONFIG_HOME:-$HOME/.config}/hazel/config.json")
typeset -g _hazel_seen=

_hazel_pick() { sed -n "s/.*\"$1\": *\"\([A-Za-z]*\)\".*/\1/p" $_hazel_files 2>/dev/null | head -n 1; }

# Phantom's slabs: the folder on red, the branch on white, each ending in a slant. The prompt hands it
# "$(git_prompt_info)" itself: oh-my-zsh only starts its background git lookup when a prompt names that.
_hazel_slabs() {
    local g=$1
    if [[ -n $g ]]; then print -rn -- "%F{red}%K{white}"$''"$g%k%F{white}"$''
    else print -rn -- "%k%F{red}"$''; fi
}

_hazel_prompt() {
    local f m stamp=
    for f in $_hazel_files; do m=; [[ -e $f ]] && zstat -A m +mtime -- $f 2>/dev/null; stamp+="$m:"; done
    [[ $stamp == $_hazel_seen ]] && return
    _hazel_seen=$stamp
    ZSH_THEME_GIT_PROMPT_CLEAN=
    case $(_hazel_pick theme) in
    Nothing) # white type, grey asides, a red dot for anything unfinished
        PROMPT='%(?.%F{white}.%F{red})●%f %B%1~%b $(git_prompt_info)%F{8}›%f '
        ZSH_THEME_GIT_PROMPT_PREFIX='%F{8}' ZSH_THEME_GIT_PROMPT_SUFFIX=' %f' ZSH_THEME_GIT_PROMPT_DIRTY=' %F{red}●' ;;
    NieR) # a square bullet, the folder in capitals, the branch in brackets
        PROMPT='%(?.%F{white}.%F{red})■%f ${(U)${(%):-%1~}} $(git_prompt_info)%F{8}▸%f '
        ZSH_THEME_GIT_PROMPT_PREFIX='%F{8}[%f' ZSH_THEME_GIT_PROMPT_SUFFIX='%F{8}]%f ' ZSH_THEME_GIT_PROMPT_DIRTY='%F{red}*' ;;
    Phantom) # red and white slabs, a star when the tree is dirty, a red cross after a failed command
        PROMPT='%K{red}%F{white}%B ${(U)${(%):-%1~}} %b$(_hazel_slabs "$(git_prompt_info)")%f%k%(?.. %F{red}%B✗%b%f) '
        ZSH_THEME_GIT_PROMPT_PREFIX=' %F{black}%B' ZSH_THEME_GIT_PROMPT_SUFFIX=' %b' ZSH_THEME_GIT_PROMPT_DIRTY=' %F{red}★' ;;
    *) # Hazel: robbyrussell's shape in the sidebar's warm colours
        PROMPT='%(?.%F{yellow}.%F{red})➜%f %F{cyan}%B%1~%b%f $(git_prompt_info)'
        ZSH_THEME_GIT_PROMPT_PREFIX='%F{magenta}'$''' ' ZSH_THEME_GIT_PROMPT_SUFFIX='%f ' ZSH_THEME_GIT_PROMPT_DIRTY=' %F{yellow}✗' ;;
    esac
}
add-zsh-hook precmd _hazel_prompt
_hazel_prompt
