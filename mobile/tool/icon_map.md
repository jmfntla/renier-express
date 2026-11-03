Style rule as applied (owner chose Material Icons, 2026-11-04): shape glyphs
use `_outlined`; single-stroke glyphs (arrows, chevrons, add, remove, check,
close, swaps) use `_rounded` for rounded line ends -- their `_outlined`
versions are the same filled strokes; filled glyphs appear only as the
selected half of a state pair (bookmark, radio, star). The brand moped logo
and the Available Riders `delivery_dining_outlined` are kept as chosen.

# Lucide to Material icon map

Covers all 118 supplied Lucide icons plus the additional multiline `LucideIcons.car` reference found in the source: 119 glyph mappings and 565 replacements across 64 Dart files.

Names are drawn only from `material_icon_names.txt`. Outlined families are preferred; directional/arrow and close/add/remove/check controls use rounded glyphs as requested. Explicit state-pair choices take precedence over outlined aliases in the supplied list. Existing `Icons.*` references are unchanged.

| Lucide | Material | note |
| --- | --- | --- |
| `LucideIcons.arrowDown` | `Icons.arrow_downward_rounded` | Rounded directional/control glyph per the requested style. |
| `LucideIcons.arrowLeft` | `Icons.arrow_back_rounded` | Rounded directional/control glyph per the requested style. |
| `LucideIcons.arrowLeftRight` | `Icons.swap_horiz_rounded` | Rounded directional/control glyph per the requested style. |
| `LucideIcons.arrowRight` | `Icons.arrow_forward_rounded` | Rounded directional/control glyph per the requested style. |
| `LucideIcons.arrowUp` | `Icons.arrow_upward_rounded` | Rounded directional/control glyph per the requested style. |
| `LucideIcons.arrowUpDown` | `Icons.swap_vert_rounded` | Rounded directional/control glyph per the requested style. |
| `LucideIcons.atSign` | `Icons.alternate_email_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.badgeCheck` | `Icons.verified_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.badgeDollarSign` | `Icons.paid_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.ban` | `Icons.block_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.banknote` | `Icons.payments_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.bell` | `Icons.notifications_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.bike` | `Icons.directions_bike_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.bookmark` | `Icons.bookmark_border_rounded` | Unselected bookmark; paired with bookmarkCheck. Explicit rounded state glyph. |
| `LucideIcons.bookmarkCheck` | `Icons.bookmark_rounded` | Selected bookmark; paired with bookmark. Intentional filled state glyph. |
| `LucideIcons.bookmarkPlus` | `Icons.bookmark_add_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.bug` | `Icons.bug_report_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.calendar` | `Icons.calendar_today_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.calendarCheck` | `Icons.event_available_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.calendarSync` | `Icons.event_repeat_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.camera` | `Icons.photo_camera_outlined` | Camera capture; consolidates previous camera/photo-camera/add-a-photo glyphs. |
| `LucideIcons.car` | `Icons.directions_car_outlined` | Additional multiline reference absent from the 118-icon inventory; restores the previous car glyph. |
| `LucideIcons.chartColumn` | `Icons.analytics_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.chartNoAxesCombined` | `Icons.query_stats_outlined` | Statistics trend; consolidates previous query_stats and insights glyphs. |
| `LucideIcons.chartPie` | `Icons.pie_chart_outline_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.check` | `Icons.check_rounded` | Rounded directional/control glyph per the requested style. |
| `LucideIcons.chevronDown` | `Icons.keyboard_arrow_down_rounded` | Rounded directional/control glyph per the requested style. |
| `LucideIcons.chevronLeft` | `Icons.arrow_back_ios_new_rounded` | Rounded directional/control glyph per the requested style. |
| `LucideIcons.chevronRight` | `Icons.chevron_right_rounded` | Rounded directional/control glyph per the requested style. |
| `LucideIcons.circle` | `Icons.radio_button_unchecked_rounded` | Unselected radio; paired with circleDot. Explicit rounded state glyph. |
| `LucideIcons.circleAlert` | `Icons.error_outline_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.circleCheck` | `Icons.check_circle_outline_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.circleDot` | `Icons.radio_button_checked_rounded` | Selected radio; paired with circle. Explicit rounded state glyph. |
| `LucideIcons.circleQuestionMark` | `Icons.help_outline_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.circleX` | `Icons.cancel_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.clipboardClock` | `Icons.pending_actions_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.clipboardList` | `Icons.list_alt_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.clipboardPaste` | `Icons.assignment_return_outlined` | Approximation: restores returned-assignment clipboard with return arrow, used for returned status. |
| `LucideIcons.clock` | `Icons.schedule_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.cloud` | `Icons.wb_cloudy_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.cloudOff` | `Icons.cloud_off_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.contactRound` | `Icons.badge_outlined` | Identity badge; consolidates previous badge and assignment_ind glyphs. |
| `LucideIcons.copy` | `Icons.copy_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.download` | `Icons.download_rounded` | Rounded directional/control glyph per the requested style. |
| `LucideIcons.ellipsisVertical` | `Icons.more_vert_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.externalLink` | `Icons.open_in_new_rounded` | Rounded directional/control glyph per the requested style. |
| `LucideIcons.eye` | `Icons.visibility_outlined` | Visible state; paired with eyeOff. |
| `LucideIcons.eyeOff` | `Icons.visibility_off_outlined` | Hidden state; paired with eye. |
| `LucideIcons.fileSearch` | `Icons.content_paste_search_outlined` | Approximation: restores searchable clipboard/document, used for Delivery Guidelines. |
| `LucideIcons.fileText` | `Icons.description_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.flag` | `Icons.flag_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.gripVertical` | `Icons.drag_indicator_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.history` | `Icons.history_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.hourglass` | `Icons.hourglass_top_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.house` | `Icons.home_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.iceCreamCone` | `Icons.icecream_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.imageOff` | `Icons.broken_image_outlined` | Unavailable image; consolidates previous broken_image and image_not_supported glyphs. |
| `LucideIcons.images` | `Icons.photo_library_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.inbox` | `Icons.move_to_inbox_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.info` | `Icons.info_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.layoutGrid` | `Icons.grid_view_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.listChecks` | `Icons.checklist_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.listFilter` | `Icons.manage_search_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.locate` | `Icons.location_searching_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.locateFixed` | `Icons.my_location_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.lockKeyhole` | `Icons.lock_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.mail` | `Icons.mail_outline_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.mailCheck` | `Icons.mark_email_read_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.mailDot` | `Icons.mark_email_unread_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.map` | `Icons.map_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.mapPin` | `Icons.location_on_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.mapPinPen` | `Icons.edit_location_alt_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.mapPinPlus` | `Icons.add_location_alt_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.maximize` | `Icons.fullscreen_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.merge` | `Icons.merge_type_rounded` | Rounded directional/control glyph per the requested style. |
| `LucideIcons.messageCircle` | `Icons.chat_bubble_outline_outlined` | Outlined chat bubble; the earlier table omitted this current Lucide reference. |
| `LucideIcons.messageSquare` | `Icons.message_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.messagesSquare` | `Icons.forum_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.minus` | `Icons.remove_rounded` | Rounded directional/control glyph per the requested style. |
| `LucideIcons.moon` | `Icons.nights_stay_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.motorbike` | `Icons.electric_moped_outlined` | Restores electric moped; existing Material brand logo remains unchanged. |
| `LucideIcons.octagonAlert` | `Icons.report_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.package` | `Icons.inventory_2_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.pencil` | `Icons.edit_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.phone` | `Icons.phone_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.plus` | `Icons.add_rounded` | Rounded directional/control glyph per the requested style. |
| `LucideIcons.radio` | `Icons.sensors_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.refreshCw` | `Icons.refresh_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.route` | `Icons.route_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.ruler` | `Icons.straighten_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.search` | `Icons.search_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.shield` | `Icons.shield_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.signature` | `Icons.gesture_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.signpost` | `Icons.directions_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.slidersHorizontal` | `Icons.tune_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.split` | `Icons.call_split_rounded` | Rounded directional/control glyph per the requested style. |
| `LucideIcons.star` | `Icons.star_outline_rounded` | Unselected/unrated star; paired with starCheck. Explicit rounded state glyph. |
| `LucideIcons.starCheck` | `Icons.star_rounded` | Selected/rated star; paired with star. Intentional filled state glyph. |
| `LucideIcons.stickyNote` | `Icons.notes_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.store` | `Icons.store_mall_directory_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.sun` | `Icons.wb_sunny_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.tag` | `Icons.tag_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.target` | `Icons.adjust_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.timer` | `Icons.timer_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.timerOff` | `Icons.timer_off_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.trash2` | `Icons.delete_outline_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.trendingUp` | `Icons.trending_up_rounded` | Rounded directional/control glyph per the requested style. |
| `LucideIcons.triangleAlert` | `Icons.warning_amber_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.trophy` | `Icons.emoji_events_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.truck` | `Icons.local_shipping_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.user` | `Icons.person_outline_outlined` | person_outline_outlined exists in the supplied list; use that outlined family. |
| `LucideIcons.userCheck` | `Icons.how_to_reg_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.userPlus` | `Icons.person_add_alt_1_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.userRoundX` | `Icons.person_off_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.warehouse` | `Icons.warehouse_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.x` | `Icons.close_rounded` | Rounded directional/control glyph per the requested style. |
| `LucideIcons.zap` | `Icons.flash_on_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.zoomIn` | `Icons.zoom_in_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |
| `LucideIcons.zoomOut` | `Icons.zoom_out_outlined` | Outlined Material equivalent; based on the previous reverse mapping. |

## Preserved Material icons

- `mobile/lib/widgets/app_ui.dart`: `Icons.electric_moped_rounded` in the brand logo.
- `mobile/lib/screens/admin/admin_home_screen.dart`: `Icons.delivery_dining_outlined` on the Available Riders stat card.

## Skipped (needs behaviour change)

None. Only icon references and Lucide import lines are changed in Dart files.

## Closest-match limitations

- `clipboardPaste` -> `Icons.assignment_return_outlined`: restores the return-arrow clipboard used for returned status; it is an approximation of the Lucide paste glyph.
- `fileSearch` -> `Icons.content_paste_search_outlined`: restores the searchable clipboard used for Delivery Guidelines; it is an approximation of a searchable file.

## Verification

- A Python script verified all 119 chosen names against `material_icon_names.txt`.
- Every changed Dart file exactly matches the mapped substitutions plus Lucide import deletion; all 8 changed test files have no other edited lines.
- Per-file counts total 565 replacements; existing Material references and all four state pairs are preserved.
- `rg -n 'LucideIcons|lucide_icons' mobile/lib mobile/test` returned no matches (exit 1).
- `git diff --check` passed. Flutter, analysis, tests, rendering/parity, and the reskin guard were not run.

## Per-file changes and replacement counts

Each file below replaces its Lucide references according to the table and removes its Lucide import. Counts exclude imports and existing Material references. No other Dart lines are changed.

| File | Replacements |
| --- | ---: |
| `mobile/lib/screens/admin/admin_ai_insights_screen.dart` | 4 |
| `mobile/lib/screens/admin/admin_analytics_screen.dart` | 12 |
| `mobile/lib/screens/admin/admin_batch_detail_screen.dart` | 28 |
| `mobile/lib/screens/admin/admin_create_order_screen.dart` | 14 |
| `mobile/lib/screens/admin/admin_generate_batches_flow_screen.dart` | 29 |
| `mobile/lib/screens/admin/admin_home_screen.dart` | 14 |
| `mobile/lib/screens/admin/admin_invite_codes_screen.dart` | 13 |
| `mobile/lib/screens/admin/admin_orders_screen.dart` | 37 |
| `mobile/lib/screens/admin/admin_profile_screen.dart` | 16 |
| `mobile/lib/screens/admin/admin_rider_detail_screen.dart` | 6 |
| `mobile/lib/screens/admin/admin_shell_screen.dart` | 4 |
| `mobile/lib/screens/admin/batch_add_orders_screen.dart` | 6 |
| `mobile/lib/screens/admin/batch_split_screen.dart` | 4 |
| `mobile/lib/screens/admin/member_review_screen.dart` | 14 |
| `mobile/lib/screens/admin/regenerate_batches_screen.dart` | 6 |
| `mobile/lib/screens/admin/rider_form_screen.dart` | 5 |
| `mobile/lib/screens/auth/account_status_screen.dart` | 5 |
| `mobile/lib/screens/auth/forgot_password_screen.dart` | 5 |
| `mobile/lib/screens/auth/login_screen.dart` | 2 |
| `mobile/lib/screens/auth/pending_approval_screen.dart` | 3 |
| `mobile/lib/screens/auth/register_screen.dart` | 11 |
| `mobile/lib/screens/auth/verify_email_screen.dart` | 1 |
| `mobile/lib/screens/common/account_settings_screens.dart` | 8 |
| `mobile/lib/screens/common/notification_preferences_screen.dart` | 2 |
| `mobile/lib/screens/common/notifications_screen.dart` | 16 |
| `mobile/lib/screens/common/support_screens.dart` | 8 |
| `mobile/lib/screens/common/terms_of_service_screen.dart` | 1 |
| `mobile/lib/screens/member/address_form_screen.dart` | 6 |
| `mobile/lib/screens/member/address_picker_screen.dart` | 13 |
| `mobile/lib/screens/member/booking_detail_screen.dart` | 32 |
| `mobile/lib/screens/member/create_booking_screen.dart` | 26 |
| `mobile/lib/screens/member/member_home_screen.dart` | 6 |
| `mobile/lib/screens/member/member_onboarding_screen.dart` | 7 |
| `mobile/lib/screens/member/member_orders_screen.dart` | 10 |
| `mobile/lib/screens/member/member_profile_screen.dart` | 18 |
| `mobile/lib/screens/member/member_shell_screen.dart` | 6 |
| `mobile/lib/screens/member/saved_addresses_screen.dart` | 8 |
| `mobile/lib/screens/rider/delivery_execution_screen.dart` | 18 |
| `mobile/lib/screens/rider/delivery_pod_screen.dart` | 13 |
| `mobile/lib/screens/rider/pickup_proof_screen.dart` | 5 |
| `mobile/lib/screens/rider/rider_delivery_history_screen.dart` | 9 |
| `mobile/lib/screens/rider/rider_earnings_screen.dart` | 4 |
| `mobile/lib/screens/rider/rider_home_screen.dart` | 6 |
| `mobile/lib/screens/rider/rider_profile_screen.dart` | 18 |
| `mobile/lib/screens/rider/rider_route_screen.dart` | 11 |
| `mobile/lib/screens/rider/rider_shell_screen.dart` | 4 |
| `mobile/lib/utils/status_palette.dart` | 18 |
| `mobile/lib/widgets/app_ui.dart` | 4 |
| `mobile/lib/widgets/developer_mode_tile.dart` | 1 |
| `mobile/lib/widgets/email_verification_banner.dart` | 1 |
| `mobile/lib/widgets/form_screen.dart` | 1 |
| `mobile/lib/widgets/map_fullscreen_page.dart` | 4 |
| `mobile/lib/widgets/offline_banner.dart` | 1 |
| `mobile/lib/widgets/profile_avatar.dart` | 3 |
| `mobile/lib/widgets/route_preview_map.dart` | 4 |
| `mobile/lib/widgets/simulated_clock_banner.dart` | 1 |
| `mobile/test/admin_orders_screen_test.dart` | 1 |
| `mobile/test/booking_detail_screen_test.dart` | 1 |
| `mobile/test/delivery_pod_draft_test.dart` | 1 |
| `mobile/test/field_helper_copy_test.dart` | 1 |
| `mobile/test/member_address_alignment_test.dart` | 3 |
| `mobile/test/mobile_alignment_automation_ids_test.dart` | 1 |
| `mobile/test/notifications_screen_test.dart` | 21 |
| `mobile/test/register_screen_test.dart` | 4 |
| **Total (64 files)** | **565** |
