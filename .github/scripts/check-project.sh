#!/usr/bin/env bash
# Install, build and test every stack in this repository; CI runs exactly this.
#
#   bash .github/scripts/check-project.sh            run the checks
#   DRY_RUN=1 bash .github/scripts/check-project.sh  only print the plan
#
# Stacks: npm (typecheck/lint/test/build scripts), Python (syntax check, plus
# pytest when there are tests), Maven, Gradle (wrapper only), Go, Cargo, .NET
# and shell scripts. Every check runs even if an earlier one fails; the script
# exits non-zero if any failed. Note: lint scripts that use --fix can rewrite
# files on a local run.
set -uo pipefail

project=${1:-.}
root=$(git rev-parse --show-toplevel)
dir="$root/$project"
[ -d "$dir" ] || { echo "no such project: $project" >&2; exit 2; }
cd "$dir" || exit 2

dry=${DRY_RUN:-0}
export CI=true
failures=()
ran=0
summary() { [ -n "${GITHUB_STEP_SUMMARY:-}" ] && echo "$1" >> "$GITHUB_STEP_SUMMARY"; return 0; }

# run <label> <cwd> <command...>
run() {
    local label=$1 cwd=$2 rc=0
    shift 2
    ran=$((ran + 1))
    if [ "$dry" = 1 ]; then
        printf '  %-44s (in %s) %s\n' "$label" "${cwd#"$root"/}" "$*"
        return 0
    fi
    echo "::group::$label"
    (cd "$cwd" && "$@") || rc=$?
    echo "::endgroup::"
    if [ "$rc" -ne 0 ]; then
        failures+=("$label")
        echo "::error title=$project::$label failed (exit $rc)"
        summary "- ❌ $label"
    else
        summary "- ✅ $label"
    fi
}

# Tracked files of this project matching a pattern (never node_modules etc.).
tracked() { git ls-files -- "$@" | grep -vE '(^|/)(node_modules|\.next|dist|build|vendor)/'; }

# Top-most folders containing one of the given manifest names.
topmost_dirs() {
    tracked "${@/#/**/}" "$@" | xargs -n1 dirname 2>/dev/null | sort -u \
        | awk '{ for (i = 1; i <= n; i++) if (seen[i] == "." || index($0 "/", seen[i] "/") == 1) next; seen[++n] = $0; print }'
}

# A folder with a .ci-skip file (its first line says why) is left out, along
# with everything under it. For code that can't build in CI, such as a stub
# that needs a desktop SDK: the skip and its reason show in the job summary.
ci_skipped() {
    local d=$1 reason
    while :; do
        if [ -f "$dir/$d/.ci-skip" ]; then
            reason=$(head -n1 "$dir/$d/.ci-skip")
            echo "notice: skipping $1 (.ci-skip in $d: $reason)"
            summary "- ⏭️ $1 skipped: $reason"
            return 0
        fi
        [ "$d" = . ] && return 1
        d=$(dirname "$d")
    done
}

# Quiet variant for paths inside a unit: true if the path or a parent has .ci-skip.
under_ci_skip() {
    local d=$1
    while :; do
        [ -f "$dir/$d/.ci-skip" ] && return 0
        [ "$d" = . ] && return 1
        d=$(dirname "$d")
    done
}

summary "### $project"

# --- npm -------------------------------------------------------------------
node_units=$(tracked '**/package.json' 'package.json' | xargs -n1 dirname 2>/dev/null | sort -u)
skip_under=()
for unit in $node_units; do
    ci_skipped "$unit" && continue
    for ws in "${skip_under[@]+"${skip_under[@]}"}"; do
        [ "$ws" = . ] && continue 2
        case "$unit/" in "$ws"/*) continue 2 ;; esac
    done
    pkg="$dir/$unit"
    info=$(node -e '
        const p = require(process.argv[1] + "/package.json");
        const s = p.scripts || {};
        const pw = /\bplaywright test\b/.test(s.test || "") ? "pw" : "-";
        console.log([p.workspaces ? "ws" : "-", pw, ...["typecheck", "lint", "test", "build"].filter((k) => s[k])].join(" "));
    ' "$pkg" 2>/dev/null) || { failures+=("$unit: invalid package.json"); continue; }
    read -r ws pw scripts <<< "$info"
    [ "$ws" = ws ] && skip_under+=("$unit")
    [ -z "$scripts" ] && [ "$ws" != ws ] && continue
    if [ -f "$pkg/package-lock.json" ]; then
        run "npm ci ($unit)" "$pkg" npm ci --no-audit --no-fund
    else
        run "npm install ($unit)" "$pkg" npm install --no-audit --no-fund --package-lock=false
    fi
    # Playwright suites need a browser; CI=true makes such configs run Chromium only.
    if [ "$pw" = pw ]; then
        run "playwright install chromium ($unit)" "$pkg" npx playwright install --with-deps chromium
    fi
    for s in typecheck lint test build; do
        case " $scripts " in *" $s "*) run "npm run $s ($unit)" "$pkg" npm run "$s" ;; esac
    done
    if [ "$ws" = ws ] && [ -z "$scripts" ]; then
        for s in typecheck test build; do
            run "npm run $s --workspaces ($unit)" "$pkg" npm run "$s" --workspaces --if-present
        done
    fi
done

# --- Python ----------------------------------------------------------------
if [ -n "$(tracked '*.py' | head -1)" ]; then
    run "python syntax" "$dir" bash -c "git ls-files -z -- '*.py' | xargs -0 python -m py_compile"
    # Tests run per unit: the nearest folder (up to the project root) with its
    # own requirements.txt or pyproject.toml. Each unit gets a fresh virtualenv
    # with only its own dependencies, like a standalone repo's CI.
    py_tests=$(tracked '**/test_*.py' 'test_*.py' '**/*_test.py')
    # pytest_unit <python> <args...>: exit 5 means pytest collected no tests
    # (all skipped by a conftest, say), which isn't a failure.
    pytest_unit() {
        local py=$1 rc=0
        shift
        "$py" -m pytest -q "$@" || rc=$?
        [ "$rc" -eq 5 ] && return 0
        return "$rc"
    }
    py_unit_of() {
        local u
        u=$(dirname "$1")
        while [ "$u" != . ] && [ ! -f "$u/requirements.txt" ] && [ ! -f "$u/pyproject.toml" ]; do
            u=$(dirname "$u")
        done
        echo "$u"
    }
    py_units=$(while IFS= read -r t; do [ -n "$t" ] && py_unit_of "$t"; done <<< "$py_tests" | sort -u)
    while IFS= read -r unit; do
        [ -n "$unit" ] || continue
        ci_skipped "$unit" && continue
        udir="$dir/$unit"
        venv="${RUNNER_TEMP:-${TMPDIR:-/tmp}}/check-$(echo "$project/$unit" | tr '/.' '__')"
        # Pass the unit's test folders (not files, so conftest.py collect_ignore
        # applies) and leave out nested units, which run on their own.
        args=()
        while IFS= read -r d; do
            [ -n "$d" ] && args+=("$d")
        done < <(while IFS= read -r t; do
            [ -n "$t" ] && [ "$(py_unit_of "$t")" = "$unit" ] || continue
            if under_ci_skip "$(dirname "$t")"; then
                echo "notice: skipping $(dirname "$t") (.ci-skip)" >&2
                continue
            fi
            dirname "${t#"$unit"/}"
        done <<< "$py_tests" | sort -u)
        [ "${#args[@]}" -gt 0 ] || continue
        while IFS= read -r other; do
            [ -n "$other" ] && [ "$other" != "$unit" ] || continue
            if [ "$unit" = . ]; then
                args+=("--ignore=$other")
            elif [ "${other#"$unit"/}" != "$other" ]; then
                args+=("--ignore=${other#"$unit"/}")
            fi
        done <<< "$py_units"
        run "python venv ($unit)" "$udir" python -m venv --clear "$venv"
        if [ -f "$udir/requirements.txt" ]; then
            run "pip install -r requirements.txt ($unit)" "$udir" "$venv/bin/python" -m pip install -q -r requirements.txt pytest
        elif [ -f "$udir/pyproject.toml" ]; then
            run "pip install . ($unit)" "$udir" "$venv/bin/python" -m pip install -q . pytest
        else
            run "pip install pytest ($unit)" "$udir" "$venv/bin/python" -m pip install -q pytest
        fi
        run "pytest ($unit)" "$udir" pytest_unit "$venv/bin/python" "${args[@]}"
    done <<< "$py_units"
fi

# --- JVM / Go / Rust / .NET -----------------------------------------------
for unit in $(topmost_dirs pom.xml); do
    ci_skipped "$unit" && continue
    run "mvn verify ($unit)" "$dir/$unit" mvn -B -ntp verify
done
for unit in $(topmost_dirs build.gradle build.gradle.kts); do
    ci_skipped "$unit" && continue
    if [ -x "$dir/$unit/gradlew" ]; then
        run "gradle build ($unit)" "$dir/$unit" ./gradlew build --no-daemon
    else
        echo "notice: $unit uses Gradle without a wrapper (gradlew); skipped"
    fi
done
for unit in $(topmost_dirs go.mod); do
    ci_skipped "$unit" && continue
    run "go build + test ($unit)" "$dir/$unit" bash -c 'go build ./... && go test ./...'
done
for unit in $(topmost_dirs Cargo.toml); do
    ci_skipped "$unit" && continue
    run "cargo test ($unit)" "$dir/$unit" cargo test
done
for proj in $(tracked '*.csproj'); do
    ci_skipped "$(dirname "$proj")" && continue
    run "dotnet build ($proj)" "$dir" dotnet build "$proj" --nologo
done

# --- Shell -----------------------------------------------------------------
if [ -n "$(tracked '*.sh' | head -1)" ]; then
    run "shell syntax" "$dir" bash -c "git ls-files -z -- '*.sh' | xargs -0 -n1 bash -n"
fi

if [ "$dry" = 1 ]; then exit 0; fi
if [ "$ran" -eq 0 ]; then
    echo "No checks apply to $project (docs/content only)."
    summary "- ℹ️ no code checks apply"
fi
if [ "${#failures[@]}" -gt 0 ]; then
    printf '\n%s: %d check(s) failed:\n' "$project" "${#failures[@]}"
    printf '  - %s\n' "${failures[@]}"
    exit 1
fi
echo "$project: all $ran check(s) passed"
