enum ClaudeScript {
    static let contents = #"""
    #!/bin/sh
    input=$(cat; printf x)
    input=${input%x}
    record() {
        dir="$HOME/Library/Application Support/Revlimiter/claude-usage"
        [ -d "$dir" ] && [ ! -L "$dir" ] || return
        [ -n "$(/usr/bin/find "$dir/active" -type f -mmin -1440 2>/dev/null)" ] || return
        field() { printf '%s' "$input" | /usr/bin/plutil -extract "$1" "$2" -o - - 2>/dev/null; }
        limits=$(field rate_limits json) || return
        id=$(field session_id raw) || return
        case $id in '' | *[!A-Za-z0-9-]*) return ;; esac
        transcript=$(field transcript_path raw) || return
        sampled=$(/usr/bin/stat -f %m "$transcript" 2>/dev/null) || return
        umask 077
        set -C
        temporary="$dir/.$id.$$"
        printf '{"v":1,"sampled_at":%s,"rate_limits":%s}' "$sampled" "$limits" > "$temporary" && /bin/mv -f "$temporary" "$dir/$id.json"
    }
    (record) > /dev/null 2>&1
    [ "$#" -gt 0 ] || exit 0
    printf '%s' "$input" | /bin/sh -c "$1"
    """#
}