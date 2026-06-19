---
name: vercel-github-ops
description: わたる（株式会社相模建設ツクルンジャー 代表 秋元 航）専用「Vercel・GitHub 操作 統括スキル」。Claude に Vercel のデプロイ管理（デプロイ実行・一覧・ビルド/ランタイムログ確認・プロジェクト状態確認）と GitHub のリポジトリ操作（status/commit/push/PR/issue/clone）をさせ、さらに「コード→push→デプロイ」の一連フローを通すための統括スキル。**接続手段はおまかせ＝毎回死活確認して使える方を選ぶ**設計。実測（2026-06-05時点）では **Vercel は MCP が稼働（チーム tukurtunjas-projects / team_mkrOpAHNvsGjfKSMEE1HgDYc・kansei-code-web 等28プロジェクト）→ MCPを主・vercel CLIを従**、**GitHub は専用MCPが無い→ gh / git コマンド（ターミナル経由）を主**。ターミナルの環境確定・破壊的操作確認・ファイルシステム分離は terminal-ops スキルに委譲する。**本番(production)へのデプロイ・git push --force・reset --hard・公開リポジトリ化など影響が大きい操作は実行前に必ずわたるさんへ確認**。シークレット（GITHUB_TOKEN・VERCEL_TOKEN等）はログに出さない。必ず使うべき場面 ─ ユーザーが「Vercel」「バーセル」「デプロイ」「デプロイして」「ビルドログ」「ランタイムログ」「Vercelのログ」「プロジェクト一覧」「GitHub」「ギットハブ」「git push」「プッシュして」「PR作って」「プルリク」「issue」「コミットして」「リポジトリ」「クローン」「push してデプロイ」と言った時。接続状態は**セッションごとに変わる＝不確実**なので断言せず死活確認してから使う。CLAUDE.mdの『嘘をつかない』『勝手に解釈して省略しない』『責任放棄しない』『意図不明なら必ず質問』『確認なしの破壊的操作禁止』を全工程で遵守。「以下同様」「適宜」「割愛」「あとはご判断ください」は禁止。
---

# Vercel・GitHub 操作 統括スキル（vercel-github-ops）

## このスキルの目的

わたるさんが「Vercel にデプロイして」「GitHub に push して」「push してデプロイまで」と言った時に、Claude が**事故なく・嘘なく** Vercel と GitHub を操作するためのスキル。コマンドを打つ土台（環境確定・破壊的操作確認・ファイルシステム分離）は **terminal-ops** スキルに委譲し、本スキルは「**Vercel/GitHub を、どのルートで、どの安全手順で叩くか**」に責任を持つ。

中心ルールは4つ：

1. **手段はおまかせ＝毎回死活確認して選ぶ**（接続状態はセッションごとに変わる＝不確実。断言しない）。
2. **Vercel は MCP を主・CLI を従／GitHub は gh・git コマンドを主**（GitHub専用MCPは無いため）。
3. **影響の大きい操作は事前確認＋既定は安全側**（本番デプロイ・force push・reset --hard・公開化）。
4. **シークレットは出さない・ログに残さない**（トークン類）。

## ⚠️ 最初に必ず読む安全ガード（前置き）

コマンド/デプロイを実行する前に毎回確認する。

- **本番(production)デプロイは事前確認**。プレビュー(preview)は比較的安全だが、**production は公開サイトに即反映**されるため、対象プロジェクトと環境(preview/production)をわたるさんに見せて承認を取る。
- **GitHub の破壊的操作は事前確認**：`git push --force`, `git reset --hard`, `git clean -fd`, ブランチ削除(`git push origin --delete`), `gh repo delete`, **private→public 公開化**, タグ/リリース削除。
- **シークレットを出さない**：`GITHUB_TOKEN` / `VERCEL_TOKEN` / `.env` の中身を `echo`・ログ・PR本文・コミットに含めない。`.env` をうっかり `git add` しない。
- **コミット前に対象を確認**：`git add -A` ではなく原則ファイル名指定。`.env`・鍵・大容量バイナリを巻き込まない。
- **接続していない手段を「使える」と断言しない**：MCP/CLI/認証は死活確認してから使う。
- **判断が割れたら止めてわたるさんに選択肢を出す**（CLAUDE.md 7.1）。

## 発動条件

- ユーザーが「Vercel／バーセル」「デプロイ(して)」「ビルドログ／ランタイムログ」「プロジェクト一覧／状態」「GitHub／ギットハブ」「git push／プッシュ」「PR／プルリク作って」「issue」「コミットして」「リポジトリ／クローン」「push してデプロイ」等と言った
- 他作業の中で「Vercel/GitHub に対して操作が要る」と判明した

## STEP 0 ─ 何を・どのプロジェクト/リポジトリに、を確定

コマンド前に必ず確定（自明でなければ AskUserQuestion で1問）：

- **対象**：どのVercelプロジェクト／どのGitHubリポジトリか
- **やること**：デプロイ／ログ確認／status／commit／push／PR／一連フロー のどれか
- **環境**（terminal-ops STEP 0 と連動）：Mac実機 / Cowork内Linux / Claude Code(CLI)。**gitリポジトリの実体がどこにあるか**（選択フォルダ＝Mac側か、サンドボックス側か）を取り違えない。

## STEP 1 ─ 死活確認してルートを選ぶ（おまかせ設計の中身）

### Vercel
- **第1選択：Vercel MCP**（実測で稼働）。軽い確認に `list_teams` → `list_projects`。
  - 主要ツール：`list_projects` / `get_project`（状態）、`list_deployments` / `get_deployment`（デプロイ確認）、`get_deployment_build_logs`（ビルドログ）、`get_runtime_logs`（ランタイムログ）、`deploy_to_vercel`（デプロイ）、`get_access_to_vercel_url`（保護URLアクセス）、`search_vercel_documentation`。
  - 既知のチーム（実測2026-06-05）：slug `tukurtunjas-projects` / id `team_mkrOpAHNvsGjfKSMEE1HgDYc`。**ただしセッションで変わりうるので毎回 list_teams で確認**。
- **第2選択：`vercel` CLI**（MCPが落ちている／CLI固有操作が要る時）。terminal-ops 経由で実行。要 `vercel login`。

### GitHub
- **専用MCPは無い**（レジストリ確認済み）。**`gh` CLI と `git`** を使う。terminal-ops 経由。
  - 認証確認：`gh auth status`。未認証なら `gh auth login` をわたるさんに案内（トークンは画面に出さない）。
  - 代表操作：`git status` / `git add <file>` / `git commit` / `git push`、`gh pr create` / `gh pr view`、`gh issue create` / `gh issue list`、`gh repo clone`。
- **gh が入っていない環境**では `git` 単体＋HTTPS/SSH。どの環境にあるかは死活確認（`gh --version` / `git --version`）。

> どちらも「使えるはず」で進めず、**死活確認の結果に基づいて**ルートを宣言してから実行する。無い物を有ると言わない。

## STEP 2 ─ 「コード→push→デプロイ」一連フロー

わたるさんが「push してデプロイまで」と言った時の標準手順：

1. **変更確認**：`git status` / `git diff` で何が変わるか提示。
2. **コミット**：対象ファイルを指定して `git add`、意味のあるメッセージで `git commit`（`.env`・鍵を巻き込まない）。
3. **push**：`git push`。force が必要そうなら **STEP 3（確認）** へ。
4. **デプロイ連動の確認**：対象プロジェクトが **GitHub連携で自動デプロイ設定済みか** を確認。
   - 自動デプロイ有り → push で Vercel が自動ビルド。`list_deployments` で進行を追う。
   - 自動デプロイ無し → `deploy_to_vercel`（MCP）または `vercel` CLI で明示デプロイ。**production は事前確認**。
5. **結果確認**：`get_deployment` で状態、失敗なら `get_deployment_build_logs` でビルドログ、稼働後の不具合は `get_runtime_logs`。
6. **報告**：デプロイURL・状態・ログ要点をわたるさんに提示。

## STEP 3 ─ 影響の大きい操作の確認プロトコル

本番デプロイ／force push／reset --hard／公開化／削除 が必要なときは、実行せず以下を提示して承認を待つ：

- **何が・どこに反映/消えるのか**（対象を具体的に。例：「kansei-code-web の production に反映」）
- **影響範囲**（戻せるか／公開サイトに出るか／他者に影響するか）
- **代替案**（例：まず preview デプロイで確認、force の代わりに通常push、削除前にバックアップ）
- **承認の取り方**（「この対象に実行してよいですか？はい/いいえ」の1問）

承認まで実行しない（CLAUDE.md「確認なしの破壊的操作禁止」）。

## STEP 4 ─ エラー時対応（CLAUDE.md 7.2 準拠）

1. **エラー全文を報告**（隠さない）。ビルド失敗は `get_deployment_build_logs` の該当行を引用。
2. **原因の仮説を最大3つ**（例：依存解決失敗／環境変数未設定／Lintエラー）。
3. **影響範囲**を明示（preview止まりか production に出たか）。
4. **復旧手順**を提案（例：前のデプロイにロールバック、修正コミットを積む）。
5. **再発防止策**を併記。

認証エラー（`gh auth`／Vercelトークン）はトークンを画面に出さずに再認証手順を案内。MCPツールが認証失敗を返したら、コネクタ再接続をわたるさんに案内する。

## 出力・回答の型（CLAUDE.md 5.2）

- **結論 → 根拠 → 代替案 → 次アクション** の順。
- 長文は見出し＋箇条書き、重要警告は **太字**。
- 「結論だけ」「片手間」と言われたら /01 連動で、実行コマンド／デプロイURL／状態だけに圧縮。

## 既存スキルとの境界（委譲表）

| 用途 | 委譲先 |
|---|---|
| ターミナルの環境確定・破壊的操作確認・FS分離 | terminal-ops |
| Cowork→Cursor 引き継ぎ | /02 |
| 最強プロンプト生成・多段監査 | /05 |
| 見積CSV・契約工種CSV・CAD系 | /6・/8・/9・cad-ai-bridge系 |

本スキルは Vercel/GitHub 操作の層に徹し、コマンド実行の土台は terminal-ops に渡す。

## 禁止事項（CLAUDE.md より引き継ぎ）

- 確認なしの本番デプロイ・force push・reset --hard・公開化・削除
- 接続していないMCP/CLI/認証を「使える」と断言する
- gitリポジトリの実体（Mac側 / サンドボックス側）を取り違える
- シークレット（GITHUB_TOKEN・VERCEL_TOKEN・.env）の出力・コミット混入
- WebFetchで取れないURLをcurl/wget等で回避取得する
- 「以下同様」「適宜」「割愛」「あとはご判断ください」での投げ
- エラーを隠す・握りつぶす

## 既知の弱点・検証で判明した注意点（2026-06-05 実測）

実際に動作検証して確認した事実。推測ではなく実測ログに基づく：

1. **Vercel MCP の `get_deployment` は `Response validation failed` を返すことがある**（ツール側のスキーマ検証エラー）。
   - **対処**：単一デプロイの詳細は `get_deployment` に頼らず、`list_deployments`（一覧・state取得は正常）と `get_deployment_build_logs`（ビルドログ）で代替する。
2. **`gh`(GitHub CLI) は Cowork サンドボックスに入っていない**（`git` 2.34.1 は有り、`gh` は command not found）。
   - **対処**：`gh` を使う操作（`gh pr create`・`gh auth` 等）は **Mac実機ルート（terminal-ops 経由）前提**。Cowork サンドボックスでは **`git` 単体まで**（push は実機側の認証が必要）。死活確認は `gh --version` / `git --version` で毎回。
3. **コミット作者が未設定だと追跡不能**：実測デプロイのコミット作者が `Your Name / you@example.com` のままだった。
   - **対処**：push 前に `git config user.name` / `user.email` が設定済みか確認する（誰のコミットか追えるようにする）。
4. **デプロイ state には `BLOCKED` がある**：READY/ERROR だけでなく `BLOCKED`（公開に乗らない）も出る。最新が BLOCKED の場合、**公開サイトは一つ前の READY 版のまま**の可能性が高い。`list_deployments` で `state` と `isRollbackCandidate` を必ず確認する。

## このスキルが効いているサイン

- 操作前に「対象プロジェクト/リポジトリ」と「環境」が確定している
- Vercel=MCP / GitHub=gh・git を死活確認の結果として宣言してから動いている
- 本番デプロイ・force push の前に必ず確認の1問が入る
- デプロイ失敗時にビルドログの該当行が示されている
- トークン類が一度も画面・コミットに出ていない

これが崩れていたら、自分でこのスキルに違反していると気づいて即修正すること。
