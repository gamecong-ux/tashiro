#!/usr/bin/env bash
# 全テストを並列に実行する。使い方: GODOT=/path/to/godot_console.exe tests/run_all.sh
cd "$(dirname "$0")/.." || exit 1
: "${GODOT:?環境変数 GODOT に Godot の console 版実行ファイルを指定してください}"
"$GODOT" --headless --path . --import >/dev/null 2>&1
logs=$(mktemp -d)
# 「ファイル名:引数」。時間のかかるものは分割する。
names=(test_armor_field test_ball_path test_prototype_scene:+rapid test_prototype_scene:-rapid test_random_play:0:4 test_random_play:4:8 test_random_play:8:12)
pids=()
for name in "${names[@]}"; do
	IFS=: read -r file from to <<<"$name"
	timeout 170 "$GODOT" --headless --path . --script "res://tests/$file.gd" -- $from $to >"$logs/$name" 2>&1 &
	pids+=($!)
done
status=0
for i in "${!names[@]}"; do
	wait "${pids[$i]}"
	code=$?
	echo "== ${names[$i]} (exit $code)"
	cat "$logs/${names[$i]}"
	# スクリプトエラーは終了コードに出ないことがあるため、ログでも確認する。
	if [ $code -ne 0 ] || grep -q "ERROR" "$logs/${names[$i]}"; then status=1; fi
done
rm -r "$logs"
exit $status
