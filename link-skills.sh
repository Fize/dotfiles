#!/usr/bin/env bash
# Discover skills under ~/.agents/skills and link selected ones flat into a target directory.

set -euo pipefail

SOURCE_DIR="$HOME/.agents/skills"
TARGET_DIR="$HOME/.claude/skills"

usage() {
    cat <<'EOF'
Usage: link-skills.sh [--target DIR]

Recursively scan ~/.agents/skills for SKILL.md, list every skill, and create
symlinks for the selected ones flat in the target directory.

Options:
  --target DIR   Target directory (default: ~/.claude/skills)
  -h, --help     Show this help
EOF
}

while (($# > 0)); do
    case "$1" in
        -h|--help)
            usage
            exit 0
            ;;
        --target)
            if (($# < 2)); then
                printf 'Error: --target requires a directory.\n' >&2
                usage >&2
                exit 2
            fi
            TARGET_DIR="$2"
            shift 2
            ;;
        *)
            printf 'Error: unknown argument: %s\n' "$1" >&2
            usage >&2
            exit 2
            ;;
    esac
done

if [[ -z $TARGET_DIR ]]; then
    printf 'Error: target directory must not be empty.\n' >&2
    exit 2
fi
if [[ -e $TARGET_DIR && ! -d $TARGET_DIR ]]; then
    printf 'Error: target exists but is not a directory: %s\n' "$TARGET_DIR" >&2
    exit 2
fi
if [[ ! -d $SOURCE_DIR ]]; then
    printf 'Error: source directory not found: %s\n' "$SOURCE_DIR" >&2
    exit 1
fi

NAMES=()
SRCS=()
RELS=()
STATUS=()
SELECTABLE=()
SELECTED=()

# Sorting by skill name (not full path) keeps @scope and top-level skills interleaved.
while IFS= read -r skill_md; do
    skill_dir="${skill_md%/SKILL.md}"
    # Physical paths keep generated links valid through symlinked parent directories.
    skill_dir="$(cd "$skill_dir" && pwd -P)"
    NAMES+=("${skill_dir##*/}")
    SRCS+=("$skill_dir")
    RELS+=("${skill_dir#"$SOURCE_DIR"/}")
done < <(
    find "$SOURCE_DIR" -type f -name SKILL.md -print |
        while IFS= read -r md; do
            dir="${md%/SKILL.md}"
            printf '%s\t%s\n' "${dir##*/}" "$md"
        done |
        LC_ALL=C sort -t $'\t' -k1,1 |
        cut -f2-
)

count=${#NAMES[@]}
if ((count == 0)); then
    printf 'No SKILL.md found under %s.\n' "$SOURCE_DIR"
    exit 0
fi

ready=0
linked=0
existing=0
conflict=0
selectable_count=0

for ((i = 0; i < count; i++)); do
    name="${NAMES[$i]}"
    src="${SRCS[$i]}"
    SELECTED[i]=0

    duplicate=0
    for ((j = 0; j < count; j++)); do
        if ((i != j)) && [[ "${NAMES[$j]}" == "$name" ]]; then
            duplicate=1
            break
        fi
    done

    if ((duplicate)); then
        STATUS[i]='源内同名冲突'
        SELECTABLE[i]=0
        conflict=$((conflict + 1))
        continue
    fi

    dest="$TARGET_DIR/$name"
    same_source=0
    if [[ -L $dest ]]; then
        link_target="$(readlink "$dest")"
        if [[ $link_target != /* ]]; then
            link_target="${dest%/*}/$link_target"
        fi
        resolved="$(cd "$link_target" 2>/dev/null && pwd -P || true)"
        if [[ -n $resolved && $resolved == "$src" ]]; then
            same_source=1
        fi
    fi

    if ((same_source)); then
        STATUS[i]='已链接到此源'
        SELECTABLE[i]=0
        linked=$((linked + 1))
    elif [[ -e $dest || -L $dest ]]; then
        STATUS[i]='已存在(其他来源)'
        SELECTABLE[i]=0
        existing=$((existing + 1))
    else
        STATUS[i]='可创建'
        SELECTABLE[i]=1
        ready=$((ready + 1))
        selectable_count=$((selectable_count + 1))
    fi
done

printf '\n可用技能（源：%s）：\n' "$SOURCE_DIR"
for ((i = 0; i < count; i++)); do
    printf ' %2d) %-40s %-40s %s\n' "$((i + 1))" "${NAMES[$i]}" "${RELS[$i]}" "${STATUS[$i]}"
done
printf '\n共 %d 个技能：可创建 %d，已链接 %d，已存在(其他来源) %d，源内同名冲突 %d。\n' \
    "$count" "$ready" "$linked" "$existing" "$conflict"

if ((selectable_count == 0)); then
    printf '没有可创建的技能，退出。\n'
    exit 0
fi

if [[ ! -t 0 ]]; then
    printf 'Error: interactive terminal required for selection.\n' >&2
    exit 2
fi

printf '选择编号（如 1,3,5-8；all=全部可创建；none=取消）: '
if ! IFS= read -r answer; then
    printf '\n'
    exit 0
fi
answer="${answer//[[:space:]]/}"

case "$answer" in
    ''|none)
        printf '已取消，未做任何更改。\n'
        exit 0
        ;;
esac

if [[ $answer == all ]]; then
    for ((i = 0; i < count; i++)); do
        if ((SELECTABLE[i])); then
            SELECTED[i]=1
        fi
    done
else
    IFS=',' read -r -a tokens <<< "$answer"
    token_pattern='^[0-9]+(-[0-9]+)?$'
    for token in "${tokens[@]}"; do
        if [[ ! $token =~ $token_pattern ]]; then
            printf '无效选择：%s（仅支持编号或范围，如 1,3,5-8）。\n' "$token" >&2
            exit 2
        fi
        first="${token%%-*}"
        last="${token##*-}"
        if ((first > last)); then
            printf '无效范围：%s（起始编号不能大于结束编号）。\n' "$token" >&2
            exit 2
        fi
        for ((n = first; n <= last; n++)); do
            if ((n < 1 || n > count)); then
                printf '编号越界：%s（有效范围 1-%d）。\n' "$n" "$count" >&2
                exit 2
            fi
            if ! ((SELECTABLE[$((n - 1))])); then
                printf '编号不可选：%s（状态为 %s）。\n' "$n" "${STATUS[$((n - 1))]}" >&2
                exit 2
            fi
            SELECTED[n - 1]=1
        done
    done
fi

if [[ ! -d $TARGET_DIR ]]; then
    if ! mkdir -p "$TARGET_DIR"; then
        printf 'Error: cannot create target directory: %s\n' "$TARGET_DIR" >&2
        exit 1
    fi
fi

created=0
skipped=0
failed=0
for ((i = 0; i < count; i++)); do
    if ! ((SELECTED[i])); then
        continue
    fi
    name="${NAMES[$i]}"
    src="${SRCS[$i]}"
    dest="$TARGET_DIR/$name"

    # Re-check right before linking: the target may have changed while the user was choosing.
    if [[ -e $dest || -L $dest ]]; then
        printf '跳过 %s：目标已存在，未覆盖。\n' "$name"
        skipped=$((skipped + 1))
        continue
    fi
    if ln -s "$src" "$dest"; then
        printf '已创建 %s -> %s\n' "$dest" "$src"
        created=$((created + 1))
    else
        printf '失败 %s：无法创建软链。\n' "$name" >&2
        failed=$((failed + 1))
    fi
done

printf '\n完成：已创建 %d，跳过 %d，失败 %d。\n' "$created" "$skipped" "$failed"
if ((failed > 0)); then
    exit 1
fi
