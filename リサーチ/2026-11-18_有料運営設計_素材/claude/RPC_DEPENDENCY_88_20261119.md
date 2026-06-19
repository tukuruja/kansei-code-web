# 実施順 2 — RPC 88 本の依存表（入口→認可→対象照合→JSON 生成、X-05 #2 への回答・2026-11-19）

rpc_defs_prod_20261118.sql と rpc_helpers_prod_20261118.sql（計 149 本）の本文から `public.関数(` の呼出しを再帰的に辿って作成。元データ rpc_dependency_88_20261118.tsv。表名（insert into public.xxx (…)）も「未取得の呼出先」に混ざるため、関数でないものは無視する。

- （r2・X-06 の指摘で集計を訂正）88 本の内訳: **基本 8 本（is_member / has_role / can_view_business / can_view_wages / can_write_business / site_library_can_read / member_caller_role / app_receipt_gate_base）か、その合成（can_view_money / master_is_admin / app_money_admin / schedule_can_view_unclassified / schedule_legacy_repair_allowed / app_receipt_gate）を通る RPC: 75 本**。**基本 8 本そのものが RPC として公開されているもの: 5 本**（is_member / has_role / can_view_business / can_view_wages / can_write_business。中身は auth.uid() × 所属 × active）。**基本 8 本を通らない入口: 8 本**＝ session_alive だけを通る本人向け 4 本（join_code_check / join_request_create / join_request_cancel / join_request_mine。本文中で auth.uid() と自分の申請行に限定【rpc_defs 本文】）＋ auth.uid() 直接の 4 本（app_report_session_fresh / kotae_session_retention_status / session_alive / session_verified）。認可も uid も見当たらない RPC: **0 本**。旧「84 本」は 75＋5＋4（session_alive 経由）を足した数で、言い方が不正確だった。
- 対象行の tenant_id 照合を補助関数で行う RPC: 20 本（残りは本文内で `tenant_id = p_tenant` を直接書いている。X-05 #4 の表参照）。資材・機械の resource_id と日報 doc 内の項目は**文字列の形式検査だけ**（schedule_resource_value_error は worker の resolved_id のみ会社付き照合、app_report_doc_error は形式検査）＝「DB 参照 ID」ではなく「保存用の文字列」【本文で確認。利用先の分類は未完】。
- JSON 生成関数を使う RPC: 34 本。**認可前に書込を伴う補助（app_receipt_expire 系）を使う RPC: 4 本（receipt_list / receipt_reserve / receipt_upload_target / receipt_withdraw）。expire の UPDATE は呼出者が指定した p_tenant に束縛されるだけで、呼出者の所属は見ない → 他社の期限切れ行を更新できる静的経路あり（X-06・r6 で撤回・修正候補 fix-candidates/01）。**
- 未取得だった呼出先のうち 17 本を 11-19 に取得（rpc_helpers2_prod_20261119.sql）: app_join_allowed（参加の全体スイッチ＋許可リスト。認可の代替ではなく「受付中か」の判定）／app_session_within_life・app_session_life_policy（本人のセッション寿命。auth.uid() と自分のセッションだけ）／*_request_record 3 本と master_log（記録用 INSERT。tenant_id は p_tenant、user_id は auth.uid()。認可済みの RPC 内で呼ばれる前提＝単体では会社照合なし）／app_report_strip_money_v・schedule_notes_json_as（整形。notes は tenant_id 条件つき）／トリガ 8 本（forbid_tenant_change＝tenant_id 変更禁止・touch_updated_at・schedule_sync_touch(_tenant)＝同期カウンタ・schedule_append_only・schedule_legacy_repair_append_only・schedule_migration_log_check＝資源行の会社一致検査・app_session_life_pilot_guard＝追記のみ）。同日さらに 33 本を取得（同ファイル末尾）: app_receipt_hold_member は `tenant_memberships where tenant_id=p_tenant and user_id=auth.uid() for share` の **ロックだけで、行が無くても例外を出さない**（X-06 の指摘どおり認可ではない）。書込を伴うのは schedule_legacy_repair（移行修復・schedule_legacy_repair_allowed で認可）と schedule_sync_bump（トリガから呼ばれる同期カウンタの更新）の 2 本のみ。他 31 本は整形・検査・ラベル・移行の読み取り。これで「残り未取得」は無し（元の推計を確認で置換）。旧記載: schedule_is_converted, schedule_legacy_*（移行用）, company_share_known_doc, master_fields/kind_ok/norm_text/num/table/txt/type_sql, schedule_is_uuid, member_role_label, app_receipt_norm/confirmed_error, app_ledger_date_ok, app_report_depth_ok/is_money_key, master_is_money_key, app_session_life_ms, schedule_sync_bump, schedule_request_strip, app_receipt_hold_member【未確認・名前から整形・検査用と推計】。

| RPC | 認可 | 認可関数 | 対象照合 | JSON | ロック | 認可前書込 |
|---|---|---|---|---|---|---|
| app_report_session_fresh | uid直 |  |  |  |  |  |
| can_view_business | ○ | session_alive,session_verified |  |  |  |  |
| can_view_money | ○ | can_view_business,has_role,session_alive,session_verified |  |  |  |  |
| can_view_wages | ○ | session_alive,session_verified |  |  |  |  |
| can_write_business | ○ | session_alive,session_verified |  |  |  |  |
| company_share_accept | ○ | is_member,session_alive,session_verified |  |  |  |  |
| company_share_status | ○ | is_member,session_alive,session_verified |  |  |  |  |
| company_share_status_v2 | ○ | is_member,session_alive,session_verified |  |  |  |  |
| cost_sheet_list | ○ | app_money_admin,can_view_business,can_view_money,can_write_business,has_role,session_alive,session_verified |  | app_cost_sheet_json |  |  |
| cost_sheet_save | ○ | app_money_admin,can_view_business,can_view_money,can_write_business,has_role,session_alive,session_verified | app_site_ok | app_cost_sheet_json | app_report_hold_member |  |
| deactivate_member | ○ | has_role,session_alive,session_verified |  |  |  |  |
| estimate_delete | ○ | app_money_admin,can_view_business,can_view_money,can_write_business,has_role,session_alive,session_verified |  | app_estimate_json | app_report_hold_member |  |
| estimate_list | ○ | app_money_admin,can_view_business,can_view_money,can_write_business,has_role,session_alive,session_verified |  | app_estimate_json |  |  |
| estimate_save | ○ | app_money_admin,can_view_business,can_view_money,can_write_business,has_role,session_alive,session_verified | app_site_ok | app_estimate_json | app_report_hold_member |  |
| has_role | ○ | session_alive,session_verified |  |  |  |  |
| invite_revoke | ○ | member_caller_role,session_alive,session_verified |  |  |  |  |
| is_member | ○ | session_alive,session_verified |  |  |  |  |
| join_code_check | ○ | session_alive |  |  |  |  |
| join_code_issue | ○ | has_role,session_alive,session_verified |  |  |  |  |
| join_code_revoke | ○ | has_role,session_alive,session_verified |  |  |  |  |
| join_request_cancel | ○ | session_alive |  |  |  |  |
| join_request_create | ○ | session_alive |  |  |  |  |
| join_request_decide | ○ | has_role,session_alive,session_verified |  |  |  |  |
| join_request_list | ○ | has_role,session_alive,session_verified |  |  |  |  |
| join_request_mine | ○ | session_alive |  |  |  |  |
| kotae_session_retention_status | uid直 |  |  |  |  |  |
| ledger_bank_get | ○ | app_money_admin,can_view_business,can_view_money,can_write_business,has_role,session_alive,session_verified | app_site_ok | app_ledger_bank_json |  |  |
| ledger_bank_save | ○ | app_money_admin,can_view_business,can_view_money,can_write_business,has_role,session_alive,session_verified | app_site_ok | app_ledger_bank_json | app_report_hold_member |  |
| ledger_list | ○ | app_money_admin,can_view_business,can_view_money,can_write_business,has_role,session_alive,session_verified |  |  |  |  |
| ledger_save | ○ | app_money_admin,can_view_business,can_view_money,can_write_business,has_role,session_alive,session_verified | app_juchu_error,app_site_ok |  | app_report_hold_member |  |
| ledger_settings_get | ○ | app_money_admin,can_view_business,can_view_money,can_write_business,has_role,session_alive,session_verified |  | app_ledger_settings_json |  |  |
| ledger_settings_save | ○ | app_money_admin,can_view_business,can_view_money,can_write_business,has_role,session_alive,session_verified | app_site_ok | app_ledger_settings_json | app_report_hold_member |  |
| master_delete | ○ | can_view_business,can_view_money,can_view_wages,can_write_business,has_role,master_is_admin,session_alive,session_verified | master_request_prior,master_row,master_usage | master_out | master_hold_member,master_lock |  |
| master_hide | ○ | can_view_business,can_view_money,can_view_wages,can_write_business,has_role,master_is_admin,session_alive,session_verified | master_request_prior,master_row | master_out | master_hold_member,master_lock |  |
| master_list | ○ | can_view_business,can_view_money,can_view_wages,can_write_business,has_role,master_is_admin,session_alive,session_verified |  | master_out |  |  |
| master_same_names | ○ | can_view_business,can_write_business,has_role,master_is_admin,session_alive,session_verified |  |  |  |  |
| master_save | ○ | can_view_business,can_view_money,can_view_wages,can_write_business,has_role,master_is_admin,session_alive,session_verified | master_payload_error,master_request_prior,master_row,master_write | master_out | master_hold_member,master_lock |  |
| master_usage_counts | ○ | can_write_business,has_role,master_is_admin,session_alive,session_verified | master_row,master_usage |  |  |  |
| member_link_worker | ○ | member_caller_role,session_alive,session_verified | app_link_worker |  |  |  |
| member_reactivate | ○ | member_caller_role,session_alive,session_verified |  |  |  |  |
| member_set_name | ○ | member_caller_role,session_alive,session_verified |  |  |  |  |
| member_set_role | ○ | member_caller_role,session_alive,session_verified |  |  |  |  |
| member_unlink_worker | ○ | member_caller_role,session_alive,session_verified |  |  |  |  |
| member_workers | ○ | member_caller_role,session_alive,session_verified |  |  |  |  |
| members_list | ○ | member_caller_role,session_alive,session_verified |  |  |  |  |
| pipeline_delete | ○ | can_write_business,session_alive,session_verified |  | site_pipeline_items,site_pipeline_row_json |  |  |
| pipeline_list | ○ | can_view_business,session_alive,session_verified |  | site_pipeline_items,site_pipeline_row_json |  |  |
| pipeline_save | ○ | can_write_business,session_alive,session_verified |  | site_pipeline_items,site_pipeline_row_json |  |  |
| receipt_cancel | ○ | app_receipt_gate,app_receipt_gate_base,can_view_business,can_view_money,can_write_business,has_role,session_alive,session_verified |  | app_receipt_json | app_receipt_hold_member,app_receipt_lock_ctx |  |
| receipt_commit | ○ | app_receipt_gate,app_receipt_gate_base,can_view_business,can_view_money,can_write_business,has_role,session_alive,session_verified |  | app_receipt_json | app_receipt_hold_member |  |
| receipt_consent_accept | ○ | app_receipt_gate_base,can_write_business,session_alive,session_verified |  |  | app_receipt_hold_member,app_receipt_lock_ctx |  |
| receipt_consent_status | ○ | app_receipt_gate_base,can_write_business,session_alive,session_verified |  |  | app_receipt_hold_member,app_receipt_lock_ctx |  |
| receipt_list | ○ | app_receipt_gate,app_receipt_gate_base,can_view_business,can_view_money,can_write_business,has_role,session_alive,session_verified |  | app_receipt_json | app_receipt_hold_member,app_receipt_lock_ctx | app_receipt_expire |
| receipt_ocr_gate | ○ | app_receipt_gate,app_receipt_gate_base,can_write_business,session_alive,session_verified |  |  | app_receipt_hold_member,app_receipt_lock_ctx |  |
| receipt_reserve | ○ | app_receipt_gate,app_receipt_gate_base,can_view_business,can_view_money,can_write_business,has_role,session_alive,session_verified |  | app_receipt_json | app_receipt_hold_member,app_receipt_lock_ctx | app_receipt_expire |
| receipt_upload_target | ○ | app_receipt_gate,app_receipt_gate_base,can_view_business,can_view_money,can_write_business,has_role,session_alive,session_verified |  | app_receipt_json | app_receipt_hold_member,app_receipt_lock_ctx | app_receipt_expire_one |
| receipt_view_target | ○ | app_receipt_gate,app_receipt_gate_base,can_view_business,can_view_money,can_write_business,has_role,session_alive,session_verified |  |  | app_receipt_hold_member,app_receipt_lock_ctx |  |
| receipt_withdraw | ○ | app_receipt_gate,app_receipt_gate_base,can_view_business,can_view_money,can_write_business,has_role,session_alive,session_verified |  | app_receipt_json | app_receipt_hold_member,app_receipt_lock_ctx | app_receipt_expire_one |
| report_approval_list | ○ | can_view_business,can_view_money,can_write_business,has_role,session_alive,session_verified |  | app_approval_json |  |  |
| report_approve | ○ | can_view_business,can_view_money,can_write_business,has_role,session_alive,session_verified |  | app_approval_json | app_report_hold_member,app_report_lock |  |
| report_delete | ○ | can_view_business,can_view_money,can_write_business,has_role,session_alive,session_verified | app_report_request_prior | app_report_json,app_report_strip_money | app_report_hold_member,app_report_lock |  |
| report_link_receipt | ○ | app_receipt_gate,app_receipt_gate_base,can_view_business,can_view_money,can_write_business,has_role,session_alive,session_verified |  |  | app_report_hold_member,app_report_lock |  |
| report_list | ○ | can_view_business,can_view_money,can_write_business,has_role,session_alive,session_verified |  | app_report_json,app_report_strip_money |  |  |
| report_receipt_list | ○ | app_receipt_gate,app_receipt_gate_base,can_view_business,can_view_money,can_write_business,has_role,session_alive,session_verified | app_report_link_current |  |  |  |
| report_reopen | ○ | can_view_business,can_view_money,can_write_business,has_role,session_alive,session_verified | app_report_request_prior | app_report_json,app_report_strip_money | app_report_hold_member,app_report_lock |  |
| report_save | ○ | can_view_business,can_view_money,can_write_business,has_role,session_alive,session_verified | app_report_doc_error,app_report_payload_error,app_report_request_prior | app_report_json,app_report_strip_money | app_report_hold_member,app_report_lock |  |
| report_submit | ○ | can_view_business,can_view_money,can_write_business,has_role,session_alive,session_verified | app_report_request_prior | app_report_json,app_report_strip_money | app_report_hold_member,app_report_lock |  |
| report_unapprove | ○ | can_view_business,can_view_money,can_write_business,has_role,session_alive,session_verified |  | app_approval_json | app_report_hold_member,app_report_lock |  |
| report_unlink_receipt | ○ | app_receipt_gate,app_receipt_gate_base,can_view_business,can_view_money,can_write_business,has_role,session_alive,session_verified | app_report_link_current |  | app_report_hold_member,app_report_lock |  |
| schedule_catalog_search | ○ | can_view_business,session_alive,session_verified |  |  |  |  |
| schedule_delete | ○ | can_view_business,can_view_wages,can_write_business,schedule_can_view_unclassified,session_alive,session_verified | schedule_request_prior | schedule_json,schedule_notes_json,schedule_request_reproject |  |  |
| schedule_legacy_repair | ○ | can_view_business,can_view_wages,can_write_business,has_role,master_is_admin,schedule_can_view_unclassified,schedule_legacy_repair_allowed,session_alive,session_verified |  |  | master_hold_member |  |
| schedule_legacy_repair_list | ○ | can_view_business,can_view_wages,can_write_business,has_role,master_is_admin,schedule_can_view_unclassified,schedule_legacy_repair_allowed,session_alive,session_verified |  |  |  |  |
| schedule_list | ○ | can_view_business,can_view_wages,schedule_can_view_unclassified,session_alive,session_verified,site_library_can_read |  | schedule_json,schedule_notes_json |  |  |
| schedule_review_list | ○ | can_view_business,can_view_wages,schedule_can_view_unclassified,session_alive,session_verified |  |  |  |  |
| schedule_save | ○ | can_view_business,can_view_wages,can_write_business,schedule_can_view_unclassified,session_alive,session_verified | schedule_apply_resources,schedule_payload_error,schedule_request_prior,schedule_resource_value_error | schedule_json,schedule_notes_json,schedule_request_reproject |  |  |
| schedule_save_imported | ○ | can_view_business,can_view_wages,can_write_business,schedule_can_view_unclassified,session_alive,session_verified | schedule_apply_resources,schedule_payload_error,schedule_request_prior,schedule_resource_value_error | schedule_json,schedule_notes_json,schedule_request_reproject |  |  |
| schedule_sync_state | ○ | can_view_business,can_view_wages,schedule_can_view_unclassified,session_alive,session_verified,site_library_can_read |  |  |  |  |
| session_alive | uid直 |  |  |  |  |  |
| session_verified | uid直 |  |  |  |  |  |
| site_library_can_read | ○ | can_view_business,session_alive,session_verified |  |  |  |  |
| site_library_confirm_upload | ○ | can_view_business,session_alive,session_verified,site_library_can_read |  |  |  |  |
| site_library_rpc | ○ | can_view_business,session_alive,session_verified,site_library_can_read |  |  |  |  |
| site_span_list | ○ | can_view_business,session_alive,session_verified |  |  |  |  |
| trade_master_hide | ○ | can_view_business,can_view_money,can_write_business,has_role,session_alive,session_verified |  |  | app_report_hold_member |  |
| trade_master_list | ○ | can_view_business,can_view_money,can_write_business,has_role,session_alive,session_verified |  |  |  |  |
| trade_master_save | ○ | can_view_business,can_view_money,can_write_business,has_role,session_alive,session_verified |  |  | app_report_hold_member |  |
| ukerunja_import_dupes | ○ | can_write_business,session_alive,session_verified |  |  |  |  |