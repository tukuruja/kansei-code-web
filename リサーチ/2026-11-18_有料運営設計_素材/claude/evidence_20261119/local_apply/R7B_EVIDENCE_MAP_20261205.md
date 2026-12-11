# 候補 #3 r7（説明訂正版）と試験 r7b の証拠対応表（2026-12-05・Claude）

試験 r7b は Codex X-20 の残り①②への対応。各 run の JSON に試験 SHA と 9 関数 md5 が入っている（lockwait は script_sha256・functions_md5、replay は script_sha256・functions_md5、r11 は summary.acl_evidence.script_sha256・functions_md5_9rpcs）。lockwait の各ケースには比較ハッシュ本体 snap_before／snap_after、基準の取り方 snap_before_source、保持側の状態 holder_state を保存。

| 版・結果 | ファイル | sha256 |
|---|---|---|
| fix-candidates/03_recheck_after_lock_r7_9rpcs.sql | claude/fix-candidates/03_recheck_after_lock_r7_9rpcs.sql | b89c37db4c4c5e8fb112d3f0c5a6ad8f27edd12757ee17f272f4086e7f0f60bf |
| fix-candidates/03_recheck_after_lock_r7_9rpcs.before-comment-fix.sql | claude/fix-candidates/03_recheck_after_lock_r7_9rpcs.before-comment-fix.sql | 812adefb6e140bb0e0b88c27c87568a6672915ec47f9941f58b022d25302e5b2 |
| fix-candidates/00_revert_9rpcs_prod_original.sql | claude/fix-candidates/00_revert_9rpcs_prod_original.sql | 365d0ee5e53e9333ee9503d4050ca141136e425ba5b1224d530a127539c06668 |
| rpc_defs_prod_20261118.sql | claude/rpc_defs_prod_20261118.sql | e5e457f6cac5982992b4766933bdf6bdea799882c2c61c120c878c30df19b58d |
| tests/lockwait-check.cjs | claude/tests/lockwait-check.cjs | da3ea011ea6275de21e5efac6c9e8ab07fc183b73b88c61a0198c495e6ad66ad |
| tests/lockwait-check.r7.bak.cjs | claude/tests/lockwait-check.r7.bak.cjs | ab5203023caa1c1e96baf7cde9c945a6dc3ae426b4baadc0e9d4ccfe3bf6dcd3 |
| tests/replay-check.cjs | claude/tests/replay-check.cjs | eee161b4da27aaef8ec8e101745e08ccdb6fb5012f0042aafff7f2b7a792af45 |
| tests/xtenant-check.cjs | claude/tests/xtenant-check.cjs | f2e8703c84f4ac8479aedb3c58c93675bb4ca137d8283b9847075d2281b2f1a8 |
| tests/out/lockwait-pre-r7b.json | claude/tests/out/lockwait-pre-r7b.json | e45f649ddc647beb3970cdcb23c6f3ad00d9cbb4fceb75b80c75a87871762059 |
| tests/out/lockwait-post-r7b.json | claude/tests/out/lockwait-post-r7b.json | 10104f7d2fa72e4ba0634d106d71ca34036415e5e2dee6fa63f7666608340d1b |
| tests/out/replay-result-post03r7b.json | claude/tests/out/replay-result-post03r7b.json | 25dc8790c2cfec147c8bc7c39c69c42f8c78cb352da4691466ac6df47257f8fd |
| tests/out/xtenant-result-r11-post03r7b.json | claude/tests/out/xtenant-result-r11-post03r7b.json | df5e40ffe156d4cdd5d685a0d20d05407d275532d8c059766c8faa7c73112421 |

## 各 run と 9 関数の状態

| run | id | 時刻(UTC) | 試験 SHA(先頭16) | schedule_save md5 | member_reactivate md5 |
|---|---|---|---|---|---|
| lockwait pre-r7b | mxaf304f | 2026-12-05T12:57:04.570Z | da3ea011ea6275de | 8f8ffe800ff030b16cc23dfe0fa3d52b | ce031177f7b42cce68d54f8f691e45fd |
| lockwait post-r7b | mxaf4agj | 2026-12-05T12:58:04.616Z | da3ea011ea6275de | 03cabde17e3dd90c8e4f2259dc787b7d | dde5faf05bba5f56bc019ff3d4016b75 |
| replay post03r7b | mxaf5kh3 | 2026-12-05T12:59:04.181Z | eee161b4da27aaef | 03cabde17e3dd90c8e4f2259dc787b7d | dde5faf05bba5f56bc019ff3d4016b75 |
| r11 post03r7b | - | 2026-12-05T12:59:11.237Z | f2e8703c84f4ac84 | 03cabde17e3dd90c8e4f2259dc787b7d | dde5faf05bba5f56bc019ff3d4016b75 |

本番原本の md5: 08_9rpcs_md5_prod_original.txt、r7 適用後: 08_9rpcs_md5_after_r7.txt（説明訂正版の r7 を当てても同じ md5 であることを 12-05 に確認）。
