【指示ID YOTEI-OPS-20261118 / X-19 / 製品修正候補 #3 r6＋#3b（9 RPC）の再検証 / 呼出スキル ai-coordinator 2026-10-13-v1】
あなたは Codex。X-18 の 5 点への対応を検証する。製品コードは編集しない。本番・手元 DB に接続しない。日本語。先頭に判定: ①候補 r6（fix-candidates/03_recheck_after_lock_r6_9rpcs.sql）の受入（合格／条件付き／不合格）と本番適用前の条件（最大 5 件・当日／手元）、②X-15 ①の「製品の安全上の不足」が閉じたか、無料試用開始前の水準（残りは「製品の安全」か「試験の形式」かを明記）。
## 今回の変更点（手元のみ・11-21 00〜01 時）
- 候補 r6（r5 からの差分・X-18 の 5 点）: (1) pipeline_save の「現場名から現場 ID を補う」分岐も select を FOR UPDATE にして再判定（書込前） (2) member_reactivate の名簿待ち後に owner_only（office 対象は owner だけ）も再評価 (3) **各書込の直後に再判定し、失効していれば RAISE（42501）で全部を取り消す**（schedules の INSERT/UPDATE、schedules の削除 UPDATE、sites の status UPDATE、site_pipeline の削除 UPDATE、tenant_memberships の role/display_name UPDATE、workers UPDATE、invites UPDATE の直後。トリガの同期 rev 待ちやセッション失効を閉じる。この経路だけ応答が 200/forbidden でなく 403/42501） (4) 資料庫: 会社鍵 813 の後に cfg を再読し enabled でなければ library_disabled（confirm_upload と同じ） (5) 資料庫: 文書行の後の再検査は admin 限定だけにし、削除済みの扱いは各操作の原条件に任せる（restore は owner/office が可）。ファイル行の後は原仕様どおり削除済みも拒否。
- 競合試験 r4 tests/lockwait-check.cjs: 追加ケース＝pipeline_save の現場名分岐（site_id なし・site_name だけ）で現場行の待ち／member_reactivate の office 対象で待ち中に owner→office 降格／資料庫 prepare の待ち中に site_library_settings.enabled=false／schedule_save の同期 rev 行（会社単位）を保持して待たせ、待ち中に auth.sessions を削除。正常対照＝削除済み文書の restore（owner・検証済み）が通ること、read_only 会社の download 可・prepare は read_only 拒否。合否は 鍵保持・保持 pid にブロックされた待ち・待ち後の拒否・行不変・正常対照 の全部。
  - **pre（原本）out/lockwait-pre.json/.md: 22 ケースすべて通った**（現場名分岐・office 対象の降格・設定無効化・同期 rev 待ち中のセッション削除も通る。member_reactivate の名簿行 2 件は原本が no-op で待ちなし）。restore 対照は試験側の未検証セッションで 403（後に修正）。
  - **post（r6）out/lockwait-post.json/.md: 22 ケースすべて拒否・行不変・待ちを観測**（降格→forbidden(owner_only)、無効化→403/library_disabled、セッション削除→403/forbidden＝RAISE で取り消し）。正常対照 3 件すべて成立（restore 200/ok・download 200/ok・prepare 403/read_only）。
- 再送 r4（r6 適用）out/replay-result-post03r6: 15 ケース合格。全体試験 r11 を r6 適用で**単独**再実行 → 298 結果の判定は候補前と同一・対照 88/88（out/xtenant-result-r11-post03r6）。※1 回目は競合試験と並行実行して global 表の変化を誤検出したので無効（台帳に記録）。
- md5: 原本 08_9rpcs_md5_prod_original.txt、r6 適用後 08_9rpcs_md5_after_r6.txt。ハッシュ out/HASHES_20261120.txt。
## 読むもの
answers/CODEX_X-18_候補3r5検証.md、fix-candidates/03_recheck_after_lock_r6_9rpcs.sql、claude/rpc_defs_prod_20261118.sql（9 関数の原本）、tests/lockwait-check.cjs、out/lockwait-pre/post、out/replay-result-post03r6.md、out/xtenant-result-r11-post03r6.md。
## 点検
1. X-18 の 5 点の到達点（1 点ずつ）。書込後の RAISE 再判定の設計（応答型が変わる経路・部分書込の取消・デッドロックの新規成立の有無）の評価。9 関数の差分と原仕様の保持（restore・read_only・既存応答）。
2. 競合試験 r4 の設計と結果の読み方（pre 22・post 22・対照 3）。
3. 本番適用前の条件（当日／手元）と、適用時に採る証拠（#1 の prod_apply と同じ型）。
4. X-15 ①の「製品の安全上の不足」は閉じたか。無料試用開始前の水準の判定と残り（最大 5 件・各 1 行・「製品の安全」か「試験の形式」か）。
