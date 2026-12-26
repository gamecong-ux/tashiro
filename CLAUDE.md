# 田代ゲーム（仮）

怪人に支配された町を、装甲を破壊できる主人公が取り戻すゲーム。ジャンルは成人向け脱衣ブロック崩し。
現在は初期プロトタイプ段階で、仮素材のみを使う。仕様は [docs/GAME_SPEC.md](docs/GAME_SPEC.md) を参照。

## 開発環境

- Godot 4.7.2（Forward+ / D3D12）、GDScript
- 基準解像度 1280×720
- Godot MCP アドオン（`addons/godot_mcp`）。既存の設定を維持し、変更しない

## ディレクトリ構成

| 場所 | 内容 |
| --- | --- |
| `scenes/prototype/` | 検証シーン（現在のメインシーン） |
| `scripts/prototype/` | 検証シーンのスクリプト |
| `shaders/` | シェーダー |
| `assets/prototype/character/` | 立ち絵の5枚（`coat` / `cardigan` / `shirt` / `tanktop` / `shorts` の `.webp` から `tools/build_character_layers.gd` で生成） |
| `assets/prototype/` | ロボットの仮素材。テスト用（`tools/generate_placeholder_art.gd` で生成） |
| `tools/` | 開発用スクリプト |
| `tests/` | 自動テスト |
| `docs/` | 仕様書と実装ログ |

## 実装規約

- 変数・引数・戻り値に型を付ける。インデントはタブ、コメントは日本語。
- 装甲の状態は `ArmorField` だけが持つ。描画と衝突判定は必ず同じデータを参照する。
- 弾の軌道計算は `BallPath` に集約し、実際の移動と予測表示で同じ関数を使う。
- 調整値は `PrototypeTuning` に置く。
- ゲームルールの変更や機能追加を独断で行わない。

## テスト方法

Git Bash で実行する。全テストを並列で実行し、15秒前後で終わる。

```bash
GODOT="/c/path/to/Godot_v4.7.2-stable_win64_console.exe" tests/run_all.sh
```

個別に実行する場合: `"$GODOT" --headless --path . --script res://tests/test_ball_path.gd`

新しい `class_name` を追加した直後は `--import` を一度実行する（`run_all.sh` は自動で行う）。

## Git運用

- リモート: `https://github.com/gamecong-ux/tashiro.git`
- 作業ブランチを切って作業する（STEP 1 は `feature/armor-break-prototype`）。
- コミット・プッシュ・PR作成は、ユーザーの試遊と承認の後に行う。
- force push、`reset --hard` などの破壊的操作は禁止。
- `.godot/` と `addons/godot_mcp/cache/` は管理対象外。

## 開発体制

- ユーザー: 企画判断、優先順位決定、試遊
- ChatGPT: 企画、仕様設計、実装指示作成、レビュー
- Claude Code: 実装、Godot設定、テスト、実装報告

## 実装報告のルール

- 日本語で報告し、同じ内容を `docs/IMPLEMENTATION_LOG.md` に記録する。
- 実行していないテストは「未確認」と書く。未確定の仕様を確定事項として書かない。
- 操作感や楽しさの評価はユーザーの試遊に委ねる。
