【指示ID YOTEI-OPS-20261118 / X-18 / 製品修正候補 #3 r5＋#3b（9 RPC）の再検証 / 呼出スキル ai-coordinator 2026-10-13-v1】
あなたは Codex。X-17 の不合格理由（資料庫のファイル待ち後に文書条件を再評価しない・pipeline_save の関連現場 UPDATE と member_reactivate の workers UPDATE の待ち・競合試験の不足）への対応を検証する。製品コードは編集しない。本番・手元 DB に接続しない。日本語。先頭に判定: ①候補 r5（fix-candidates/03_recheck_after_lock_r5_9rpcs.sql）の受入（合格／条件付き／不合格）と本番適用前の条件（最大 5 件・当日／手元）、②X-15 ①の「製品の安全上の不足」が閉じたか、無料試用開始前の水準の判定（残りは「製品の安全」か「試験の形式」かを明記）。
## 今回の変更点（手元のみ）
- 候補 r5: X-17 (1) 資料庫は文書行・ファイル行（2 箇所）の待ち後に、取り直した役割で文書の visibility='admin'・deleted_at を再検査（降格した worker に管理者限定文書の ok/file や既存ファイルを返さない）。(2) pipeline_save は関連現場 sites の行ロックを**パイプライン行を書く前**（現場の存在確認の select を FOR UPDATE に）で取り、そこで再判定（r4 では UPDATE 直前に置き、拒否を返しても先行書込が残ることを競合試験で検出→r5 で修正）。(3) member_reactivate は所属更新の前に名簿行を FOR UPDATE で取り再判定。schedule の資材行・同期 rev は同じ予定の鍵の中で動く（schedule_apply_resources は schedule_lock の後）ので対象外とした（根拠は候補のコメント）。資料庫の cfg.enabled 再読は会社鍵 813 の中で設定変更側も直列化される前提（要確認と明記）。
- 競合試験 r3 tests/lockwait-check.cjs: 追加ケース＝資料庫の降格（管理者限定文書の authorize_download と prepare 既存ファイル。owner が待ち中に worker へ降格）、pipeline_save の関連現場 sites 行の待ち、member_reactivate の名簿行の待ち、member_set_name の別値、read_only 会社の正常対照（download 可・prepare は read_only 拒否）。合否は 鍵保持・保持 pid にブロックされた待ちの観測・待ち後の拒否・行不変・正常対照 の全部。run に 9 関数 md5・script sha。
  - **pre（原本）out/lockwait-pre.json/.md: 18 ケースすべて通った**（降格した worker が管理者限定文書の ok/file を受け取る経路も実行で確認。member_reactivate（名簿行）は原本が status='inactive' 条件で更新するため no-op で待ちが出ない）。
  - **post（r5）out/lockwait-post.json/.md: 18 ケースすべて拒否（200/forbidden または 403）・行不変・待ちを観測・正常対照成功、read_only 会社の download=200/ok・prepare=403/read_only**。
  - r4 の post では pipeline_save（関連現場の行待ち）だけ「拒否は返すが site_pipeline が変わる」で不合格 → r5 で解消（out/lockwait-post は r5）。
- 再送 r4（r5 適用状態）out/replay-result-post03r5: 15 ケース合格。全体試験 r11 を r5 適用状態で再実行 → 298 結果の判定は候補前と同一（out/xtenant-result-r11-post03r5）。
- 原本 md5 evidence_20261119/local_apply/08_9rpcs_md5_prod_original.txt、r5 適用後 08_9rpcs_md5_after_r5.txt。ハッシュ out/HASHES_20261120.txt（r5 と試験 r3 を含む）。
## 読むもの
answers/CODEX_X-17_候補3r3検証.md、fix-candidates/03_recheck_after_lock_r5_9rpcs.sql、claude/rpc_defs_prod_20261118.sql（9 関数の原本）、tests/lockwait-check.cjs、out/lockwait-pre/post、out/replay-result-post03r5.md、out/xtenant-result-r11-post03r5.md。
## 点検
1. 9 関数の差分が「再認可の追加（と pipeline_save の現場 select への FOR UPDATE 追加）だけ」で、応答・順番・鍵順序・例外の型・原仕様の条件を変えていないか（1 関数ずつ）。残る待ち点があれば具体に（UPDATE 自体の行ロックも含めて）。
2. 競合試験 r3 の設計と結果の読み方。pre 18 件・post 18 件の意味。
3. 本番適用前の条件（当日／手元）と、適用時に採る証拠（候補 #1 の prod_apply と同じ型で）。
4. X-15 ①の「製品の安全上の不足」は閉じたか。無料試用開始前の水準の判定と残り（最大 5 件・各 1 行・「製品の安全」か「試験の形式」か）。
