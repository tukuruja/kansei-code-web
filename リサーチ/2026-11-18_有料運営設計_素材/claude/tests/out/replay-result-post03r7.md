# 再送・権限変更後・失効後の試験（2026-12-05T12:46:40.389Z・run mxaepmbz）
判定: pass=true  不合格=なし

| ケース | OK | 確認 | 応答 | 変化した表 |
|---|---|---|---|---|
| 1 同一受付番号・同内容の再送 schedule_save | ○ | first_ok=true resend_same_result=true no_change_on_resend=true | 200/saved 200/saved | - |
| 2 同一受付番号・別内容の再送 schedule_save | ○ | rejected_or_same=true no_change=true | 200/request_reused | - |
| 1 同一受付番号・同内容の再送 report_save | ○ | first_ok=true resend_same_result=true no_change_on_resend=true | 200/saved 200/saved | - |
| 2 同一受付番号・別内容の再送 report_save | ○ | rejected_or_same=true no_change=true | 200/request_reused | - |
| 1 同一受付番号・同内容の再送 master_save | ○ | first_ok=true resend_same_result=true no_change_on_resend=true | 200/saved 200/saved | - |
| 2 同一受付番号・別内容の再送 master_save | ○ | rejected_or_same=true no_change=true | 200/request_reused | - |
| 1 同一受付番号・同内容の再送 receipt_reserve | ○ | first_ok=true resend_same_result=true no_change_on_resend=true | 200/reserved 200/reserved | - |
| 2 同一受付番号・別内容の再送 receipt_reserve | ○ | rejected_or_same=true no_change=true | 200/request_reused | - |
| 3 所属 inactive 後の保存 | ○ | forbidden=true no_change=true | 200/forbidden | - |
| 4 会社 suspended 後の保存 | ○ | forbidden=true no_change=true | 200/forbidden | - |
| 5 降格後に同じ受付番号で再送 | ○ | first_ok=true resend_forbidden=true no_change=true | 200/saved 200/forbidden | - |
| 6 セッション削除後に同じ受付番号で再送 | ○ | first_ok=true resend_forbidden=true no_change=true | 200/saved 200/forbidden | - |
| 7 所属 inactive 後に同じ受付番号で再送 | ○ | first_ok=true resend_forbidden=true no_change=true | 200/saved 200/forbidden | - |
| 8 会社 suspended 後に同じ受付番号で再送 | ○ | first_ok=true resend_forbidden=true no_change=true | 200/saved 200/forbidden | - |
| 9 ロック待ち中に所属 inactive | ○ | forbidden_after_wait=true no_change=true | 200/forbidden | - |