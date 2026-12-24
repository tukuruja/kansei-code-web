# 領収書 expire 分離試験 r2 pre（2026-11-19T18:27:12.756Z・run mwnvtx8y）
判定: pass=false  越境書込(ケース1)=true  不合格ケース=1 JWT=A p_tenant=B receipt_list, 1 JWT=A p_tenant=B receipt_reserve, 1 JWT=A p_tenant=B receipt_upload_target, 1 JWT=A p_tenant=B receipt_withdraw

| ケース | OK | 確認 | 応答 |
|---|---|---|---|
| 1 JWT=A p_tenant=B receipt_list | **×** | forbidden=true b_unchanged=false a_unchanged=true b_P_still_pending=false b_F_still_pending=true B.P→failed | receipt_list:200/forbidden(forbidden) |
| 1 JWT=A p_tenant=B receipt_reserve | **×** | forbidden=true b_unchanged=false a_unchanged=true b_P_still_pending=false b_F_still_pending=true B.P→failed | receipt_reserve:200/forbidden(forbidden) |
| 1 JWT=A p_tenant=B receipt_upload_target | **×** | forbidden=true b_unchanged=false a_unchanged=true b_P_still_pending=false b_F_still_pending=true B.P→failed | receipt_upload_target:200/forbidden(forbidden) |
| 1 JWT=A p_tenant=B receipt_withdraw | **×** | forbidden=true b_unchanged=false a_unchanged=true b_P_still_pending=false b_F_still_pending=true B.P→failed | receipt_withdraw:200/forbidden(forbidden) |
| 3 JWT=A p_tenant=A receipt=B | ○ | target_not_found=true withdraw_not_found=true b_unchanged=true a_unchanged=true | receipt_upload_target:200/not_found receipt_withdraw:200/not_found |
| 2 JWT=B p_tenant=B 正常対照 | ○ | list_ok=true P2_failed=true F2_pending=true reserve_reserved=true resend_duplicate=true target_ok=true withdraw_done=true new_receipt_final=true request_logged=true a_unchanged=true | receipt_list:200/ok receipt_reserve:200/reserved receipt_reserve:200/reserved receipt_upload_target:200/pending_upload receipt_withdraw:200/withdrawn |
| 4 read_only 会社の自社呼出し | ○ | forbidden=true b_unchanged=true a_unchanged=true requests_unchanged=true only_expired_row_changed=true F_still_pending=true R.P→failed | receipt_list:200/forbidden(forbidden) |
| 6 JWT=A not_after 超過 p_tenant=A | ○ | rejected=true reason_session_expired=true b_unchanged=true requests_unchanged=true only_expired_row_changed=true F_still_pending=true A.P→failed | receipt_list:200/forbidden(session_expired) |
| 5 JWT=A session行削除 p_tenant=A | ○ | forbidden=true b_unchanged=true requests_unchanged=true prior_update_observed=true A.P→failed | receipt_list:200/forbidden(forbidden) |