# 候補 #3 r7 の証拠対応表（2026-12-05・Claude）

| 版・結果 | ファイル | sha256 / md5 |
|---|---|---|
| fix-candidates/03_recheck_after_lock_r7_9rpcs.sql | claude/fix-candidates/03_recheck_after_lock_r7_9rpcs.sql | 812adefb6e140bb0e0b88c27c87568a6672915ec47f9941f58b022d25302e5b2 |
| fix-candidates/00_revert_9rpcs_prod_original.sql | claude/fix-candidates/00_revert_9rpcs_prod_original.sql | 365d0ee5e53e9333ee9503d4050ca141136e425ba5b1224d530a127539c06668 |
| rpc_defs_prod_20261118.sql | claude/rpc_defs_prod_20261118.sql | e5e457f6cac5982992b4766933bdf6bdea799882c2c61c120c878c30df19b58d |
| tests/lockwait-check.cjs | claude/tests/lockwait-check.cjs | ab5203023caa1c1e96baf7cde9c945a6dc3ae426b4baadc0e9d4ccfe3bf6dcd3 |
| tests/lockwait-check.r6.bak.cjs | claude/tests/lockwait-check.r6.bak.cjs | ce8f684c8e4aec070f6643fce209fadc80d94234183406ef357ee0b330f6442e |
| tests/replay-check.cjs | claude/tests/replay-check.cjs | c475c9b9ac0117ce69639dbd1b2dc74563b0635a44ece9583920f822f29a72b7 |
| tests/xtenant-check.cjs | claude/tests/xtenant-check.cjs | 0e383f1cfa0a15ef8c37916d8d3e10809182d0ddec002be439760b896bc81c54 |
| tests/out/lockwait-pre-r7.json | claude/tests/out/lockwait-pre-r7.json | 403ede935c053d1d583aa2964a329c04d67db5595172fe7a4b099637d8f7df92 |
| tests/out/lockwait-post-r7.json | claude/tests/out/lockwait-post-r7.json | 60e77afdc0d839e60f5684a918982726d6f5b9fdc8cd75e9493fbbb0531c9e04 |
| tests/out/replay-result-post03r7.json | claude/tests/out/replay-result-post03r7.json | b7f906d9697bf49ebf1c858a98a21024cf7e98f738bebfe580ba7db20feb6a98 |
| tests/out/xtenant-result-r11-post03r7.json | claude/tests/out/xtenant-result-r11-post03r7.json | a34b5bcaa681d53ca2d2cbb05ef0f48cebc191df95a5024cc3b509afdc6c4a0b |
| tests/out/lockwait-check_r6_to_r7.diff | claude/tests/out/lockwait-check_r6_to_r7.diff | 2a53ac79ca18ee026cf9af3db64f4f0bc857eda7036bf83ba70a006c98a691bc |

## 9 関数の md5

| 関数 | 本番原本（pre の状態） | r7 適用後（post の状態） |
|---|---|---|
| invite_revoke | 00cfaca38c589cf4ea943534de00a3c3 | 9360823a4d87477dc31f9330d564a5f1 |
| member_reactivate | ce031177f7b42cce68d54f8f691e45fd | dde5faf05bba5f56bc019ff3d4016b75 |
| member_set_name | 6deb8e92d9e637823aa7cf16ec3a1b5d | 4b5be4f763cb527815510ff9a656d01d |
| member_set_role | 7527f5a55f98f4e8fc3c7821c49506f5 | c151cfa3c68916736fd702d4d388604e |
| pipeline_delete | 18f26dc7e1dfbe38fc591f349a43a8af | 60aaa5489dbabc6b9bed792ef42c4350 |
| pipeline_save | 7a1927fc9ac83d78bcd25353251ac35f | 286ec92810ae175ef5d188d7a79c3f58 |
| schedule_delete | 750e5a2187e458bebef2426af77212bf | db36fdc6d85f3328d34bf1c3ed0b2c8c |
| schedule_save | 8f8ffe800ff030b16cc23dfe0fa3d52b | 03cabde17e3dd90c8e4f2259dc787b7d |
| site_library_rpc | af3999bac7f0190afcfb255e54a6eb58 | 99b68203b217b26eed194cc92ed1a661 |

pre-r7: run mxaemj7p 2026-12-05T12:44:16.219Z script ab5203023caa1c1e schedule_save md5 8f8ffe800ff030b16cc23dfe0fa3d52b
post-r7: run mxaensi3 2026-12-05T12:45:14.922Z script ab5203023caa1c1e schedule_save md5 03cabde17e3dd90c8e4f2259dc787b7d
