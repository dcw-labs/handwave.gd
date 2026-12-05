#!/usr/bin/env bash
# install.sh: put handwave.gd into a Godot 4 project with one command.
#
#   bash install.sh <target_godot_project> [--copy | --link] [--local | --autoload=project|override] [--scaffold-adapter=<slug>] [--mcp] [--skill] [--agents] [--out-dir=<folder>]
#   bash install.sh --selftest
#
#   --copy                    copy addons/handwave_gd into the project (the default)
#   --link                    symlink it instead: every project then runs this one checkout, and a git pull here
#                             updates them all
#   --autoload=project        add the Handwave autoload to project.godot (the default): the whole team gets F2.
#                             The autoload is a 20-line boot stub that frees itself in a release build. The
#                             addon's editor plugin is turned on too, so a release export strips the addon
#   --local                   short for --autoload=override: keeps project.godot untouched (uses gitignored override.cfg)
#   --autoload=override       add it to override.cfg instead, and ignore that file in git: project.godot is not
#                             touched and only this checkout gets the overlay
#   --scaffold-adapter=<slug> write tools/handwave_<slug>/<slug>_handwave_adapter.gd (a HandwaveAdapter subclass to
#                             fill in) and name it in project.godot's [handwave] section
#   --mcp                     write the "handwave" stdio MCP server into .mcp.json and .agents/plugins/handwave/
#   --skill                   write the operating manual into .agents/skills/handwave/SKILL.md
#   --agents                  wire both agent methods (--mcp and --skill) together
#   --out-dir=<folder>        set [handwave] out_dir (else adapter OUT_DIR, else .handwave)
#
# It is safe to run again: every step checks what is there first.
# This is a wrapper: the work is done by addons/handwave_gd/cli/handwave.py init (Python 3, no packages), which
# runs the same on Windows, macOS and Linux.
set -euo pipefail

SRC_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC="$SRC_ROOT/addons/handwave_gd"
AUTOLOAD_LINE='Handwave="*res://addons/handwave_gd/handwave_boot.gd"'

usage() { sed -n '2,22p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; }
die() { echo "install.sh: $*" >&2; exit 1; }

selftest() {
	local tmp pass=0 fail=0
	tmp="$(mktemp -d)"
	check() { # check <name> <command...>
		local name="$1"; shift
		if "$@" > /dev/null 2>&1; then pass=$((pass + 1)); else fail=$((fail + 1)); echo "FAIL: $name"; fi
	}
	has() { grep -qF -e "$2" "$1"; }
	count_is() { [ "$(grep -cF -e "$2" "$1")" = "$3" ]; }
	new_project() {
		mkdir -p "$1"
		printf 'config_version=5\n\n[application]\n\nconfig/name="T"\nrun/main_scene="res://main.tscn"\n\n[autoload]\n\nGame="*res://game.gd"\n\n[rendering]\n\nrenderer/rendering_method="gl_compatibility"\n' > "$1/project.godot"
		printf '.godot/\n' > "$1/.gitignore"
	}

	# --copy, the default, into project.godot
	local a="$tmp/copy"
	new_project "$a"
	cp "$a/project.godot" "$tmp/before.godot"
	check "copy: the installer runs" bash "$SRC_ROOT/install.sh" "$a"
	check "copy: the addon is a real folder" test -d "$a/addons/handwave_gd" -a ! -L "$a/addons/handwave_gd"
	check "copy: the boot stub and the CLI are there" test -f "$a/addons/handwave_gd/handwave_boot.gd" -a -x "$a/addons/handwave_gd/cli/handwave.py"
	check "copy: no __pycache__ is copied" test -z "$(find "$a/addons" -name '__pycache__' -print -quit)"
	check "copy: .handwave/.gdignore" test -f "$a/.handwave/.gdignore"
	check "copy: .gitignore has .handwave/ and keeps its lines" eval "grep -qxF '.handwave/' '$a/.gitignore' && grep -qxF '.godot/' '$a/.gitignore'"
	check "copy: the autoload is under [autoload], after the game's own" eval "awk '/^\[autoload\]/{s=1;next} /^\[/{s=0} s' '$a/project.godot' | tr -d '\n' | grep -qF 'Game=\"*res://game.gd\"$AUTOLOAD_LINE'"
	check "copy: no other line of project.godot changed" eval "diff <(grep -vF -e 'Handwave=' -e 'enabled=' -e '[editor_plugins]' '$a/project.godot' | grep -v '^\$') <(grep -v '^\$' '$tmp/before.godot')"
	check "copy: the editor plugin is on, so a release export strips the addon" eval "awk '/^\[editor_plugins\]/{s=1;next} /^\[/{s=0} s' '$a/project.godot' | grep -qxF 'enabled=PackedStringArray(\"res://addons/handwave_gd/plugin.cfg\")'"
	check "copy: no override.cfg" test ! -e "$a/override.cfg"
	check "copy: the copied CLI runs from the project" eval "cd '$a' && python3 addons/handwave_gd/cli/handwave.py where | grep -qF 'project  $a'"
	cp "$a/project.godot" "$tmp/once.godot"; cp "$a/.gitignore" "$tmp/once.gitignore"
	check "copy: a second run changes nothing" eval "bash '$SRC_ROOT/install.sh' '$a' && diff '$a/project.godot' '$tmp/once.godot' && diff '$a/.gitignore' '$tmp/once.gitignore'"

	# --link --scaffold-adapter=testgame
	local b="$tmp/link"
	new_project "$b"
	check "link: the installer runs" bash "$SRC_ROOT/install.sh" "$b" --link --scaffold-adapter=testgame
	check "link: the addon is a symlink to this checkout" test -L "$b/addons/handwave_gd" -a "$(readlink "$b/addons/handwave_gd")" = "$SRC"
	check "link: the adapter is scaffolded and extends HandwaveAdapter" has "$b/tools/handwave_testgame/testgame_handwave_adapter.gd" 'extends "res://addons/handwave_gd/handwave_adapter.gd"'
	check "link: [handwave] adapter/script names it" eval "awk '/^\[handwave\]/{s=1;next} /^\[/{s=0} s' '$b/project.godot' | grep -qxF 'adapter/script=\"res://tools/handwave_testgame/testgame_handwave_adapter.gd\"'"
	check "link: the autoload is in project.godot once" count_is "$b/project.godot" "$AUTOLOAD_LINE" 1
	check "link: the CLI through the symlink finds the project" eval "cd '$b' && python3 addons/handwave_gd/cli/handwave.py where | grep -qF 'project  $b'"
	echo "# mine" >> "$b/tools/handwave_testgame/testgame_handwave_adapter.gd"
	check "link: a second run keeps an edited adapter and adds nothing twice" eval "bash '$SRC_ROOT/install.sh' '$b' --link --scaffold-adapter=testgame && grep -qxF '# mine' '$b/tools/handwave_testgame/testgame_handwave_adapter.gd' && [ \$(grep -cF 'adapter/script=' '$b/project.godot') = 1 ] && [ \$(grep -cxF '.handwave/' '$b/.gitignore') = 1 ]"
	check "link, then --copy: the symlink becomes a folder and this checkout is not harmed" eval "bash '$SRC_ROOT/install.sh' '$b' --copy && test -d '$b/addons/handwave_gd' -a ! -L '$b/addons/handwave_gd' -a -f '$SRC/handwave_boot.gd'"

	# --autoload=override, and a project with no [autoload] section and no .gitignore
	local c="$tmp/override"
	mkdir -p "$c"
	printf 'config_version=5\n\n[application]\n\nconfig/name="T"\n' > "$c/project.godot"
	cp "$c/project.godot" "$tmp/before.godot"
	check "override: the installer runs" bash "$SRC_ROOT/install.sh" "$c" --local
	check "override: project.godot is not touched (no autoload, no plugin)" diff "$c/project.godot" "$tmp/before.godot"
	check "override: override.cfg has the autoload under [autoload]" eval "[ \"\$(head -1 '$c/override.cfg')\" = '[autoload]' ] && grep -qxF '$AUTOLOAD_LINE' '$c/override.cfg'"
	check "override: .gitignore is made, with override.cfg and .handwave/" eval "grep -qxF 'override.cfg' '$c/.gitignore' && grep -qxF '.handwave/' '$c/.gitignore'"
	check "override: --autoload=override still works identically" eval "bash '$SRC_ROOT/install.sh' '$c' --autoload=override && diff '$c/project.godot' '$tmp/before.godot'"
	check "project mode on a project with no [autoload]: the section is added" eval "bash '$SRC_ROOT/install.sh' '$c' && awk '/^\[autoload\]/{s=1;next} /^\[/{s=0} s' '$c/project.godot' | grep -qxF '$AUTOLOAD_LINE'"
	printf 'config_version=5\n\n[editor_plugins]\n\nenabled=PackedStringArray("res://addons/other/plugin.cfg")\n' > "$c/project.godot"
	check "a project with a plugin of its own keeps it, and gets ours beside it" eval "bash '$SRC_ROOT/install.sh' '$c' && grep -qxF 'enabled=PackedStringArray(\"res://addons/other/plugin.cfg\", \"res://addons/handwave_gd/plugin.cfg\")' '$c/project.godot'"
	check "the CLI's own init does the same as install.sh" eval "python3 '$SRC/cli/handwave.py' init '$c' && [ \$(grep -cF 'handwave_gd/plugin.cfg' '$c/project.godot') = 1 ]"

	# --mcp: opt-in, merged, and the server it names answers
	local m="$tmp/mcp"
	new_project "$m"
	check "mcp: without the flag no .mcp.json or .agents/plugins/handwave is written" eval "bash '$SRC_ROOT/install.sh' '$m' && test ! -e '$m/.mcp.json' -a ! -e '$m/.agents/plugins/handwave'"
	printf '{"mcpServers": {"other": {"command": "x"}}}\n' > "$m/.mcp.json"
	check "mcp: --mcp adds the handwave server and keeps the project's own" eval "bash '$SRC_ROOT/install.sh' '$m' --mcp && python3 -c 'import json,sys; d=json.load(open(sys.argv[1]))[\"mcpServers\"]; assert d[\"other\"] == {\"command\": \"x\"} and d[\"handwave\"][\"args\"] == [\"addons/handwave_gd/mcp/server.py\"] and d[\"handwave\"][\"env\"] == {\"HANDWAVE_OUT\": \".handwave\"}' '$m/.mcp.json'"
	check "mcp: --mcp writes .agents/plugins/handwave/{plugin.json,mcp_config.json} and runs from outside the project" eval "python3 -c 'import json,os,subprocess,sys; m=sys.argv[1]; pj=json.load(open(os.path.join(m,\".agents/plugins/handwave/plugin.json\"))); mc=json.load(open(os.path.join(m,\".agents/plugins/handwave/mcp_config.json\")))[\"mcpServers\"][\"handwave\"]; assert pj[\"name\"]==\"handwave\" and \"skills\" not in pj; r=subprocess.run([mc[\"command\"]]+mc[\"args\"], input=\"{\\\"jsonrpc\\\":\\\"2.0\\\",\\\"id\\\":1,\\\"method\\\":\\\"tools/list\\\"}\n\", capture_output=True, text=True, cwd=\"/tmp\", env={**os.environ, **mc[\"env\"]}); assert \"handwave_propose_patch\" in r.stdout' '$m'"
	cp "$m/.mcp.json" "$tmp/once.mcp"
	check "mcp: a second run changes nothing" eval "bash '$SRC_ROOT/install.sh' '$m' --mcp && diff '$m/.mcp.json' '$tmp/once.mcp'"
	check "mcp: the server the entry names lists its tools over stdio, from the project" eval "cd '$m' && printf '%s\n' '{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/list\"}' | HANDWAVE_OUT=.handwave python3 addons/handwave_gd/mcp/server.py | grep -qF 'handwave_propose_patch'"

	# --agents: both skill (preserving symlinked .agents/skills) and MCP with adapter OUT_DIR discovery
	local ag="$tmp/agents_game" ag_out="$tmp/shared_handwave_out"
	new_project "$ag"
	mkdir -p "$ag/.alt_skills" "$ag/.agents" "$ag/tools/handwave_ag" "$ag_out"
	ln -s "../.alt_skills" "$ag/.agents/skills"
	printf 'extends "res://addons/handwave_gd/handwave_adapter.gd"\nconst OUT_DIR := "%s"\n' "$ag_out" > "$ag/tools/handwave_ag/ag_handwave_adapter.gd"
	check "agents: --agents writes skill through symlink and wires adapter OUT_DIR into both CLI where and MCP configs" eval "bash '$SRC_ROOT/install.sh' '$ag' --link --agents && test -L '$ag/.agents/skills' -a -f '$ag/.alt_skills/handwave/SKILL.md' && (cd '$ag' && env -u HANDWAVE_OUT python3 addons/handwave_gd/cli/handwave.py where | grep -qF '$ag_out') && grep -qF '$ag_out' '$ag/.mcp.json' && grep -qF '$ag_out' '$ag/.agents/plugins/handwave/mcp_config.json'"

	# refusals
	check "a folder with no project.godot is refused" eval "! bash '$SRC_ROOT/install.sh' '$tmp'"
	check "a bad slug is refused" eval "! bash '$SRC_ROOT/install.sh' '$a' --scaffold-adapter='Bad Slug'"
	check "an unknown option is refused" eval "! bash '$SRC_ROOT/install.sh' '$a' --frobnicate"
	check "no target: the usage, and a failure" eval "! bash '$SRC_ROOT/install.sh'"

	rm -rf "$tmp"
	echo "INSTALL_SELFTEST $([ "$fail" = 0 ] && echo PASS || echo FAIL) $pass/$((pass + fail))"
	[ "$fail" = 0 ]
}

main() {
	local target="" mode="copy" autoload="project" slug="" mcp="" skill="" agents="" out_dir=""
	for arg in "$@"; do
		case "$arg" in
			--selftest) selftest; return ;;
			-h | --help) usage; return 0 ;;
			--copy) mode="copy" ;;
			--link) mode="link" ;;
			--local) autoload="override" ;;
			--autoload=project | --autoload=override) autoload="${arg#--autoload=}" ;;
			--scaffold-adapter=*) slug="${arg#--scaffold-adapter=}" ;;
			--mcp) mcp="--mcp" ;;
			--skill) skill="--skill" ;;
			--agents) agents="--agents" ;;
			--out-dir=*) out_dir="${arg#--out-dir=}" ;;
			-*) die "unknown option $arg (see --help)" ;;
			*) [ -z "$target" ] || die "one target project, got two: $target and $arg"; target="$arg" ;;
		esac
	done
	if [ -z "$target" ]; then
		usage >&2
		exit 2
	fi
	if [ -n "$slug" ] && ! [[ "$slug" =~ ^[a-z][a-z0-9_]*$ ]]; then
		die "--scaffold-adapter takes a slug of a-z, 0-9 and _ (it becomes a folder and a file name), got '$slug'"
	fi
	command -v python3 > /dev/null 2>&1 || die "python3 is not on the PATH. handwave.gd's CLI needs Python 3 (no packages); install it and run this again"
	local opts=("--$mode" "--autoload=$autoload")
	[ -z "$slug" ] || opts+=("--scaffold-adapter=$slug")
	[ -z "$mcp" ] || opts+=("--mcp")
	[ -z "$skill" ] || opts+=("--skill")
	[ -z "$agents" ] || opts+=("--agents")
	[ -z "$out_dir" ] || opts+=("--out-dir=$out_dir")
	exec python3 "$SRC/cli/handwave.py" init "$target" "${opts[@]}"
}

main "$@"
