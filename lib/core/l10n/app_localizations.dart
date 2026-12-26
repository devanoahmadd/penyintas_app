import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class AppLocalizations {
  AppLocalizations(this._locale, this._strings);

  final Locale _locale;
  final Map<String, String> _strings;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const delegate = _AppLocalizationsDelegate();

  static LocalizationsDelegate<AppLocalizations> delegateFor(Locale locale) =>
      _AppLocalizationsDelegate(locale);

  Locale get locale => _locale;

  String _t(String key) => _strings[key] ?? key;

  String get appName => _t('app_name');
  String get slogan => _t('slogan');
  String get taglineOnboarding => _t('tagline_onboarding');
  String get taglineAbout => _t('tagline_about');
  String get emptyStateTransactions => _t('empty_state_transactions');
  String get survivalModeCopy => _t('survival_mode_copy');
  String get milestoneCopy => _t('milestone_copy');

  String get dashboardBudgetToday => _t('dashboard_budget_today');
  String get dashboardRemaining => _t('dashboard_remaining');
  String get dashboardDaysToLive => _t('dashboard_days_to_live');
  String daysLeft(int days) =>
      _t('dashboard_days_left').replaceAll('{days}', '$days');

  String get addTransaction => _t('add_transaction');
  String get transactionLabel => _t('transaction_label');
  String get transactionAmount => _t('transaction_amount');
  String get transactionCategory => _t('transaction_category');

  String get btnSave => _t('btn_save');
  String get btnCancel => _t('btn_cancel');
  String get btnNext => _t('btn_next');
  String get btnBack => _t('btn_back');

  String get settingsLanguage => _t('settings_language');
  String get settingsTheme => _t('settings_theme');
  String get settingsThemeLight => _t('settings_theme_light');
  String get settingsThemeDark => _t('settings_theme_dark');
  String get settingsThemeSystem => _t('settings_theme_system');

  // ── Settings (D-sprint 1, #103/#112) ──
  String get settingsPageTitle => _t('settings_page_title');
  String get settingsSectionNotification => _t('settings_section_notification');
  String get settingsSectionExport => _t('settings_section_export');
  String get settingsSectionAbout => _t('settings_section_about');
  String get settingsReminderTitle => _t('settings_reminder_title');
  String get settingsReminderSubtitle => _t('settings_reminder_subtitle');
  String get settingsReminderTime => _t('settings_reminder_time');
  String get settingsPushTitle => _t('settings_push_title');
  String get settingsPushSubtitle => _t('settings_push_subtitle');
  String get settingsExportCsvTitle => _t('settings_export_csv_title');
  String get settingsExportCsvSubtitle => _t('settings_export_csv_subtitle');
  String get settingsFeedbackLabel => _t('settings_feedback_label');
  String get settingsFeedbackNoEmailApp => _t('settings_feedback_no_email_app');
  String get settingsExportFailed => _t('settings_export_failed');
  String settingsErrorReminder(String message) =>
      _t('settings_error_reminder').replaceAll('{message}', message);
  String settingsErrorPush(String message) =>
      _t('settings_error_push').replaceAll('{message}', message);
  String settingsExportSubject(String month) =>
      _t('settings_export_subject').replaceAll('{month}', month);

  String get categoryFood => _t('category_food');
  String get categoryTransport => _t('category_transport');
  String get categoryCampus => _t('category_campus');
  String get categoryData => _t('category_data');
  String get categoryShopping => _t('category_shopping');
  String get categoryFixed => _t('category_fixed');
  String get categoryIncome => _t('category_income');
  String get categoryOther => _t('category_other');

  String get errorNetwork => _t('error_network');
  String get errorAuth => _t('error_auth');
  String get loading => _t('loading');

  String get onboardingIncomeTitle => _t('onboarding_income_title');
  String get onboardingIncomeLabel => _t('onboarding_income_label');
  String get onboardingIncomeHint => _t('onboarding_income_hint');
  String get onboardingFixedTitle => _t('onboarding_fixed_title');
  String get onboardingFixedHint => _t('onboarding_fixed_hint');
  String get onboardingDateTitle => _t('onboarding_date_title');
  String get survivalModeTitle => _t('survival_mode_title');
  String get dashboardDtlLabel => _t('dashboard_dtl_label');
  String get dashboardDtlSubtitle => _t('dashboard_dtl_subtitle');
  String get dashboardSaldoLabel => _t('dashboard_saldo_label');
  String get dashboardSpendingLabel => _t('dashboard_spending_label');
  String get dashboardEmergencyLabel => _t('dashboard_emergency_label');
  String get dashboardBudgetLabel => _t('dashboard_budget_label');
  String get dashboardRecentTx => _t('dashboard_recent_tx');
  String get dashboardSeeAll => _t('dashboard_see_all');
  String get dashboardFromBudget => _t('dashboard_from_budget');
  String get dashboardStatusSafe => _t('dashboard_status_safe');
  String get dashboardStatusCaution => _t('dashboard_status_caution');
  String get dashboardStatusDanger => _t('dashboard_status_danger');
  String get dashboardSafeUntil => _t('dashboard_safe_until');
  String get navHome => _t('nav_home');
  String get navTransactions => _t('nav_transactions');
  String get navBudget => _t('nav_budget');
  String get navReport => _t('nav_report');
  String get navProfile => _t('nav_profile');

  // Saya page
  String get sayaSectionQuick => _t('saya_section_quick');
  String get sayaQuickGoals => _t('saya_quick_goals');
  String get sayaQuickReport => _t('saya_quick_report');
  String get sayaQuickSurvival => _t('saya_quick_survival');
  String get sayaSectionSettings => _t('saya_section_settings');
  String get sayaThemeLabel => _t('saya_theme_label');
  String get sayaLanguageLabel => _t('saya_language_label');
  String get sayaNotifLabel => _t('saya_notif_label');
  String get sayaSectionAccount => _t('saya_section_account');
  String get sayaVersionLabel => _t('saya_version_label');
  String get sayaLogout => _t('saya_logout');
  String get sayaLogoutConfirm => _t('saya_logout_confirm');
  String get sayaLogoutConfirmYes => _t('saya_logout_confirm_yes');
  String get sayaSectionDanger => _t('saya_section_danger');
  String get sayaDeleteAccount => _t('saya_delete_account');
  String get sayaEditProfile => _t('saya_edit_profile');
  String get sayaPerantauBadge => _t('saya_perantau_badge');
  String get deleteAccountTitle => _t('delete_account_title');
  String get deleteAccountBody => _t('delete_account_body');
  String get deleteAccountAck => _t('delete_account_ack');
  String get deleteAccountPasswordLabel => _t('delete_account_password_label');
  String get deleteAccountConfirm => _t('delete_account_confirm');
  String get deleteAccountWrongPassword => _t('delete_account_wrong_password');
  String get deleteAccountGoogleHint => _t('delete_account_google_hint');
  String get deleteAccountDone => _t('delete_account_done');

  // Budget coming soon
  String get budgetComingSoonEyebrow => _t('budget_coming_soon_eyebrow');
  String get budgetComingSoonTitle => _t('budget_coming_soon_title');
  String get budgetComingSoonBody => _t('budget_coming_soon_body');

  // Auth
  String get authLoginTitle => _t('auth_login_title');
  String get authLoginSubtitle => _t('auth_login_subtitle');
  String get authEmailLabel => _t('auth_email_label');
  String get authEmailHint => _t('auth_email_hint');
  String get authPasswordLabel => _t('auth_password_label');
  String get authPasswordHint => _t('auth_password_hint');
  String get authForgotPassword => _t('auth_forgot_password');
  String get authSignIn => _t('auth_sign_in');
  String get authNoAccount => _t('auth_no_account');
  String get authSignUpLink => _t('auth_sign_up_link');
  String get authRegisterTitle => _t('auth_register_title');
  String get authRegisterSubtitle => _t('auth_register_subtitle');
  String get authNameLabel => _t('auth_name_label');
  String get authNameHint => _t('auth_name_hint');
  String get authPasswordHintReg => _t('auth_password_hint_reg');
  String get authConfirmLabel => _t('auth_confirm_label');
  String get authConfirmHint => _t('auth_confirm_hint');
  String get authCreateAccount => _t('auth_create_account');
  String get authHasAccount => _t('auth_has_account');
  String get authSignInLink => _t('auth_sign_in_link');
  String get authResetEmailSent => _t('auth_reset_email_sent');
  String get authResetPasswordTitle => _t('auth_reset_password_title');
  String get authResetPasswordBody => _t('auth_reset_password_body');
  String get authResetPasswordCta => _t('auth_reset_password_cta');
  String get authEmailInvalidShort => _t('auth_email_invalid_short');
  String get authBack => _t('auth_back');
  String get authPasswordMin8 => _t('auth_password_min8');
  String get authOr => _t('auth_or');
  String get authGoogleCta => _t('auth_google_cta');
  String get authVerifyBannerTitle => _t('auth_verify_banner_title');
  String get authVerifyBannerBody => _t('auth_verify_banner_body');
  String get authVerifyResendCta => _t('auth_verify_resend_cta');
  String authVerifyResendWait(int seconds) =>
      _t('auth_verify_resend_wait').replaceAll('{seconds}', '$seconds');
  String get authVerifyResent => _t('auth_verify_resent');

  // Validation errors
  String get errorEmailEmpty => _t('error_email_empty');
  String get errorEmailInvalid => _t('error_email_invalid');
  String get errorPasswordEmpty => _t('error_password_empty');
  String get errorNameMin => _t('error_name_min');
  String get errorPasswordMin => _t('error_password_min');
  String get errorConfirmMismatch => _t('error_confirm_mismatch');

  // Add transaction sheet
  String get txRecordTitle => _t('tx_record_title');
  String get txIncomeLabel => _t('tx_income_label');
  String get txExpenseLabel => _t('tx_expense_label');
  String get txNominalLabel => _t('tx_nominal_label');
  String get txNominalTap => _t('tx_nominal_tap');
  String get txSectionCategory => _t('tx_section_category');
  String get txSectionNote => _t('tx_section_note');
  String get txSectionDate => _t('tx_section_date');
  String get txNoteHint => _t('tx_note_hint');
  String get txDoneBtn => _t('tx_done_btn');

  // ── Layar transaksi (D-sprint 1, #157–#160) ──
  String get txFilterAll => _t('tx_filter_all');
  String get txDateToday => _t('tx_date_today');
  String get txDateYesterday => _t('tx_date_yesterday');
  String get txEmptyTitle => _t('tx_empty_title');
  String get txEmptySub => _t('tx_empty_sub');
  String get txEmptyFilteredTitle => _t('tx_empty_filtered_title');
  String get txEmptyFilteredSub => _t('tx_empty_filtered_sub');
  String get txAddButton => _t('tx_add_button');
  String txDayCount(int count) =>
      _t('tx_day_count').replaceAll('{count}', '$count');
  String get txMonthStart => _t('tx_month_start');
  String get txSearchHint => _t('tx_search_hint');
  String get txFilterPeriod => _t('tx_filter_period');
  String get txFilterWeek => _t('tx_filter_week');
  String get txFilterMonth => _t('tx_filter_month');
  String get txFilter3Months => _t('tx_filter_3months');
  String get txFilterCustom => _t('tx_filter_custom');
  String get txFilterFrom => _t('tx_filter_from');
  String get txFilterTo => _t('tx_filter_to');
  String get txFilterAmount => _t('tx_filter_amount');
  String get txFilterReset => _t('tx_filter_reset');
  String get txFilterApply => _t('tx_filter_apply');
  String get txDetailTitle => _t('tx_detail_title');
  String get txDetailTime => _t('tx_detail_time');
  String get txDetailType => _t('tx_detail_type');
  String get txDetailTypeVariable => _t('tx_detail_type_variable');
  String get txDetailNote => _t('tx_detail_note');
  String get txDetailEdit => _t('tx_detail_edit');
  String get txDetailDuplicate => _t('tx_detail_duplicate');
  String get txDetailDelete => _t('tx_detail_delete');
  String get txDetailDeleteConfirmTitle => _t('tx_detail_delete_confirm_title');
  String get txDetailDeleteConfirmBody => _t('tx_detail_delete_confirm_body');
  String get txDetailDeleteFailed => _t('tx_detail_delete_failed');

  String get retry => _t('retry');

  // Onboarding — new keys (#125)
  String get onboardingEyebrowIncome => _t('onboarding_eyebrow_income');
  String get onboardingEyebrowFixed => _t('onboarding_eyebrow_fixed');
  String get onboardingErrorInvalidAmount =>
      _t('onboarding_error_invalid_amount');
  String get onboardingErrorAmountTooLarge =>
      _t('onboarding_error_amount_too_large');
  String get onboardingErrorSelectDate => _t('onboarding_error_select_date');
  String get onboardingErrorEmptyExpenses =>
      _t('onboarding_error_empty_expenses');
  String get onboardingErrorExpensesExceedIncome =>
      _t('onboarding_error_expenses_exceed_income');
  String get onboardingExpenseRent => _t('onboarding_expense_rent');
  String get onboardingExpenseRentHint => _t('onboarding_expense_rent_hint');
  String get onboardingExpenseUtilities => _t('onboarding_expense_utilities');
  String get onboardingExpenseUtilitiesHint =>
      _t('onboarding_expense_utilities_hint');
  String get onboardingExpenseInternet => _t('onboarding_expense_internet');
  String get onboardingExpenseInternetHint =>
      _t('onboarding_expense_internet_hint');
  String get onboardingExpensePhone => _t('onboarding_expense_phone');
  String get onboardingExpensePhoneHint => _t('onboarding_expense_phone_hint');
  String get onboardingExpenseOtherHint => _t('onboarding_expense_other_hint');
  String get onboardingErrorFixedExceedsIncome =>
      _t('onboarding_error_fixed_exceeds_income');
  String get onboardingEmergencyTargetLabel =>
      _t('onboarding_emergency_target_label');
  String onboardingEmergencyPerMonth(int pct) =>
      _t('onboarding_emergency_per_month').replaceAll('{pct}', '$pct');
  String get onboardingSliderMin => _t('onboarding_slider_min');
  String get onboardingSliderMax => _t('onboarding_slider_max');

  // Onboarding — audit fixes (2026-06-02)
  String get onboardingEmergencyTitle => _t('onboarding_emergency_title');
  String get onboardingIncomeSubtitle => _t('onboarding_income_subtitle');
  String get onboardingFixedExpenseWarning =>
      _t('onboarding_fixed_expense_warning');
  String get onboardingEyebrowEmergency => _t('onboarding_eyebrow_emergency');
  String get onboardingEmergencySubtitle => _t('onboarding_emergency_subtitle');
  String get onboardingEmergencyQuestion => _t('onboarding_emergency_question');
  String get onboardingEmergencySkip => _t('onboarding_emergency_skip');
  String get onboardingDailyBudgetLabel => _t('onboarding_daily_budget_label');
  String get onboardingDailyBudgetSuffix =>
      _t('onboarding_daily_budget_suffix');
  String onboardingDailyBudgetDaysLeft(int days) =>
      _t('onboarding_daily_budget_days_left').replaceAll('{days}', '$days');
  String onboardingDailyBudgetMonthlyLeft(String amount) =>
      _t('onboarding_daily_budget_monthly_left').replaceAll('{amount}', amount);

  // Survival Tips page & banner
  String get survivalTipsPageTitle => _t('survival_tips_page_title');
  String get survivalTipsEyebrow => _t('survival_tips_eyebrow');
  String get survivalBudgetLabel => _t('survival_budget_label');
  String survivalBudgetDaysSuggested(int days, String amount) => _t(
    'survival_budget_days_suggested',
  ).replaceAll('{days}', '$days').replaceAll('{amount}', amount);
  String survivalTipsSavingChip(String amount) =>
      _t('survival_tips_saving_chip').replaceAll('{amount}', amount);
  String survivalBannerBalance(String amount, int days) => _t(
    'survival_banner_balance',
  ).replaceAll('{amount}', amount).replaceAll('{days}', '$days');
  String get survivalTipsLink => _t('survival_tips_link');
  String get survivalTipsEmpty => _t('survival_tips_empty');

  // Goals
  String get goalsTitle => _t('goals_title');
  String get goalsEmpty => _t('goals_empty');
  String get goalsAdd => _t('goals_add');
  String goalProgressLabel(String saved, String target) => _t(
    'goal_progress_label',
  ).replaceAll('{saved}', saved).replaceAll('{target}', target);
  String goalTargetDate(String date) =>
      _t('goal_target_date').replaceAll('{date}', date);
  String get goalCompleted => _t('goal_completed');
  String get goalOverdue => _t('goal_overdue');
  String get goalAddTitle => _t('goal_add_title');
  String get goalTitleLabel => _t('goal_title_label');
  String get goalTitleHint => _t('goal_title_hint');
  String get goalAmountLabel => _t('goal_amount_label');
  String get goalDateLabel => _t('goal_date_label');
  String get goalLinkLabel => _t('goal_link_label');
  String get goalLinkNone => _t('goal_link_none');
  String get goalDeleteConfirm => _t('goal_delete_confirm');
  String goalMilestonePct(int pct) =>
      _t('goal_milestone_pct').replaceAll('{pct}', '$pct');
  String get goalDetailMarkDone => _t('goal_detail_mark_done');
  String get goalDetailDeleteTooltip => _t('goal_detail_delete_tooltip');
  String get goalDetailStatusLabel => _t('goal_detail_status_label');
  String get goalDetailStatusActive => _t('goal_detail_status_active');
  String get goalDetailDeleteTitle => _t('goal_detail_delete_title');
  String get goalDetailDeleteBtn => _t('goal_detail_delete_btn');
  String get goalDetailTip => _t('goal_detail_tip');
  String get goalDatePickerHint => _t('goal_date_picker_hint');

  // Dashboard C1 — ring delta
  String get dashboardDeltaOnTrack => _t('dashboard_delta_on_track');
  String get dashboardDeltaNearing => _t('dashboard_delta_nearing');
  String get dashboardDeltaExceeded => _t('dashboard_delta_exceeded');
  String dashboardPctOfBudget(int pct) =>
      _t('dashboard_pct_of_budget').replaceAll('{pct}', '$pct');
  String dashboardPctOfTotal(int pct) =>
      _t('dashboard_pct_of_total').replaceAll('{pct}', '$pct');

  // Dashboard C1 — section headers
  String get dashboardQuickAccess => _t('dashboard_quick_access');
  String get dashboardQuickAccessAction => _t('dashboard_quick_access_action');
  String get dashboardSeeAllAction => _t('dashboard_see_all_action');

  // Dashboard C1 — greetings
  String get dashboardGreetingMorning => _t('dashboard_greeting_morning');
  String get dashboardGreetingNoon => _t('dashboard_greeting_noon');
  String get dashboardGreetingAfternoon => _t('dashboard_greeting_afternoon');
  String get dashboardGreetingEvening => _t('dashboard_greeting_evening');

  // Dashboard C1 — saldo card
  String get dashboardBalanceHidden => _t('dashboard_balance_hidden');
  String get dashboardBalanceDetail => _t('dashboard_balance_detail');
  String get dashboardBalanceAsOf => _t('dashboard_balance_as_of');

  // Dashboard C1 — bento tiles
  String get dashboardBentoSurvivalLabel =>
      _t('dashboard_bento_survival_label');
  String get dashboardBentoSurvivalBadge =>
      _t('dashboard_bento_survival_badge');
  String get dashboardBentoSurvivalSub => _t('dashboard_bento_survival_sub');
  String get dashboardBentoBillsLabel => _t('dashboard_bento_bills_label');
  // Copy jujur saat tidak ada tagihan aktif — lihat `BillsBentoTile` (Task 7.1).
  String get dashboardBentoBillsSub => _t('dashboard_bento_bills_sub');
  String get dashboardBentoGoalsSub => _t('dashboard_bento_goals_sub');
  String get dashboardBentoScanLabel => _t('dashboard_bento_scan_label');
  String get dashboardBentoScanSub => _t('dashboard_bento_scan_sub');
  String get dashboardBentoSplitLabel => _t('dashboard_bento_split_label');
  String get dashboardBentoSplitSub => _t('dashboard_bento_split_sub');
  String get dashboardBentoChallengeLabel =>
      _t('dashboard_bento_challenge_label');
  String get dashboardBentoChallengeSub => _t('dashboard_bento_challenge_sub');

  // ── Tile Konsistensi di dashboard (Task 16) ──
  String get dashboardBentoConsistencyLabel =>
      _t('dashboard_bento_consistency_label');
  String get dashboardBentoConsistencySub =>
      _t('dashboard_bento_consistency_sub');
  String dashboardBentoConsistencyDays(int days) =>
      _t('dashboard_bento_consistency_days').replaceAll('{days}', '$days');
  String get dashboardBentoConsistencyStart =>
      _t('dashboard_bento_consistency_start');

  // Common
  String get commonComingSoon => _t('common_coming_soon');

  /// Label semantics tombol backspace keypad numerik (App Lock & onboarding).
  /// Sengaja TERPISAH dari `common_delete` walau nilainya kebetulan sama:
  /// "hapus satu digit" ≠ "hapus record" — key i18n memetakan konsep, bukan
  /// string. Bila `common_delete` kelak dipertajam ("Hapus transaksi"), label
  /// backspace tak ikut rusak.
  String get commonBackspace => _t('common_backspace');
  // 'Batal' TIDAK dibuatkan key baru — pakai getter existing `btnCancel`.
  String get commonDelete => _t('common_delete');

  // Dashboard C1 — tip card
  String get dashboardTipEyebrow => _t('dashboard_tip_eyebrow');
  String get dashboardTipText => _t('dashboard_tip_text');

  // Dashboard C1 — transaction empty
  String get dashboardTxEmpty => _t('dashboard_tx_empty');

  // Categories (extended)
  String get categoryHealth => _t('category_health');
  String get categoryInternet => _t('category_internet');

  // Onboarding — audit remediasi (#200/#201/#202)
  String get onboardingExitDialogTitle => _t('onboarding_exit_dialog_title');
  String get onboardingExitDialogBody => _t('onboarding_exit_dialog_body');
  String get onboardingExitDialogContinue =>
      _t('onboarding_exit_dialog_continue');
  String get onboardingExitDialogConfirm =>
      _t('onboarding_exit_dialog_confirm');
  String get onboardingResumeDialogTitle =>
      _t('onboarding_resume_dialog_title');
  String onboardingResumeDialogBody(int days) =>
      _t('onboarding_resume_dialog_body').replaceAll('{days}', '$days');
  String get onboardingResumeContinue => _t('onboarding_resume_continue');
  String get onboardingResumeRestart => _t('onboarding_resume_restart');
  String get onboardingResumeBanner => _t('onboarding_resume_banner');
  String get onboardingResetDialogTitle => _t('onboarding_reset_dialog_title');
  String get onboardingResetDialogCancel =>
      _t('onboarding_reset_dialog_cancel');
  String get onboardingResetDialogConfirm =>
      _t('onboarding_reset_dialog_confirm');
  String get onboardingDatePickerTitle => _t('onboarding_date_picker_title');
  String get onboardingDatePickerSubtitle =>
      _t('onboarding_date_picker_subtitle');
  String get onboardingDatePickerNote => _t('onboarding_date_picker_note');
  String get onboardingDatePickerNone => _t('onboarding_date_picker_none');
  String onboardingDatePickerUse(int date) =>
      _t('onboarding_date_picker_use').replaceAll('{date}', '$date');
  String onboardingDatePickerUseApprox(int date) =>
      _t('onboarding_date_picker_use_approx').replaceAll('{date}', '$date');
  String get onboardingWarnFixedFull => _t('onboarding_warn_fixed_full');

  // Onboarding redesign — C+ stagger
  String get onboardingEyebrowStep1 => _t('onboarding_eyebrow_step1');
  String get onboardingEyebrowStep2 => _t('onboarding_eyebrow_step2');
  String get onboardingEyebrowStep3 => _t('onboarding_eyebrow_step3');
  String get onboardingTitleIncome => _t('onboarding_title_income');
  String get onboardingTitleFixed => _t('onboarding_title_fixed');
  String get onboardingTitleDarurat => _t('onboarding_title_darurat');
  String get onboardingDoneEyebrow => _t('onboarding_done_eyebrow');
  String get onboardingDoneTitle => _t('onboarding_done_title');
  String get onboardingDoneSub => _t('onboarding_done_sub');
  String get onboardingPaydayLabel => _t('onboarding_payday_label');
  String get onboardingSkipLater => _t('onboarding_skip_later');
  String get onboardingChipOtherDate => _t('onboarding_chip_other_date');
  String get onboardingCtaStart => _t('onboarding_cta_start');
  String get onboardingCtaEnter => _t('onboarding_cta_enter');
  String get onboardingSheetDone => _t('onboarding_sheet_done');
  String get onboardingTotalLabel => _t('onboarding_total_label');
  String onboardingTotalPct(int pct) =>
      _t('onboarding_total_pct').replaceAll('{pct}', '$pct');
  String onboardingSheetTotalLabel(int pct) =>
      _t('onboarding_sheet_total_label').replaceAll('{pct}', '$pct');
  String get onboardingDailySubNoEmergency =>
      _t('onboarding_daily_sub_no_emergency');
  String onboardingDailySubSaving(String amount) =>
      _t('onboarding_daily_sub_saving').replaceAll('{amount}', amount);
  String get onboardingPctLabelLow => _t('onboarding_pct_label_low');
  String get onboardingPctNoteLow => _t('onboarding_pct_note_low');
  String get onboardingPctLabelMid => _t('onboarding_pct_label_mid');
  String get onboardingPctNoteMid => _t('onboarding_pct_note_mid');
  String get onboardingPctLabelHigh => _t('onboarding_pct_label_high');
  String get onboardingPctNoteHigh => _t('onboarding_pct_note_high');
  String get onboardingPctLabelMax => _t('onboarding_pct_label_max');
  String get onboardingPctNoteMax => _t('onboarding_pct_note_max');
  String get onboardingPctNoteSkip => _t('onboarding_pct_note_skip');
  String get onboardingStatDaily => _t('onboarding_stat_daily');
  String get onboardingStatEmergency => _t('onboarding_stat_emergency');
  String get onboardingStatIncome => _t('onboarding_stat_income');
  String get onboardingStatFixed => _t('onboarding_stat_fixed');

  // Profile Leg — B4 mini-wizard
  String get profileStepATitle => _t('profile_step_a_title');
  String get profileStepBTitle => _t('profile_step_b_title');
  String get profileLangLabel => _t('profile_lang_label');
  String get profileNameLabel => _t('profile_name_label');
  String get profileNameHint => _t('profile_name_hint');
  String get profileStatusLabel => _t('profile_status_label');
  String get profileStatusMahasiswa => _t('profile_status_mahasiswa');
  String get profileStatusPekerja => _t('profile_status_pekerja');
  String get profileCountryLabel => _t('profile_country_label');
  String get profileCityLabel => _t('profile_city_label');
  String get profileTimezoneLabel => _t('profile_timezone_label');
  String get profileTimezoneChange => _t('profile_timezone_change');
  String get profilePerantauLabel => _t('profile_perantau_label');
  String get profileHomeCountryLabel => _t('profile_home_country_label');
  String get profileHomeCityLabel => _t('profile_home_city_label');
  String get profileExitDialogTitle => _t('profile_exit_dialog_title');
  String get profileExitDialogBody => _t('profile_exit_dialog_body');
  String get profileExitDialogConfirm => _t('profile_exit_dialog_confirm');
  String get profileExitDialogContinue => _t('profile_exit_dialog_continue');
  String get profileErrorRetry => _t('profile_error_retry');
  String get profileErrorSignout => _t('profile_error_signout');

  // Profile Edit — C3
  String get profileEditTitle => _t('profile_edit_title');
  String get profileLoadError => _t('profile_load_error');
  String get profileSaved => _t('profile_saved');
  String get profileSelectCityFirst => _t('profile_select_city_first');
  String get profileDiscardTitle => _t('profile_discard_title');
  String get profileDiscardKeep => _t('profile_discard_keep');
  String get profileDiscardLeave => _t('profile_discard_leave');

  // Manage categories
  String get manageCategoriesTitle => _t('manage_categories_title');
  String get manageCategoriesSectionBuiltIn =>
      _t('manage_categories_section_built_in');
  String get manageCategoriesSectionCustom =>
      _t('manage_categories_section_custom');
  String get manageCategoriesEmpty => _t('manage_categories_empty');
  String get manageCategoriesEmptyHint => _t('manage_categories_empty_hint');
  String get manageCategoriesDeleteTitle =>
      _t('manage_categories_delete_title');
  String manageCategoriesDeleteBody(String name) =>
      _t('manage_categories_delete_body').replaceAll('{name}', name);
  String get manageCategoriesDeleteConfirm =>
      _t('manage_categories_delete_confirm');
  String get addCategoryTitle => _t('add_category_title');
  String get editCategoryTitle => _t('edit_category_title');
  String get addCategoryNameLabel => _t('add_category_name_label');
  String get addCategoryNameHint => _t('add_category_name_hint');
  String get addCategoryIconLabel => _t('add_category_icon_label');
  String get addCategoryLimitableLabel => _t('add_category_limitable_label');
  String get addCategoryLimitableSub => _t('add_category_limitable_sub');
  String get categorySuccessCreated => _t('category_success_created');
  String get categorySuccessUpdated => _t('category_success_updated');
  String get categorySuccessDeleted => _t('category_success_deleted');
  String get categoryErrorDuplicate => _t('category_error_duplicate');

  // Rekonsiliasi timezone — F5 (D3)
  String tzReconMessage(String city) =>
      _t('tz_recon_message').replaceAll('{city}', city);
  String get tzReconConfirm => _t('tz_recon_confirm');
  String get tzReconDismiss => _t('tz_recon_dismiss');
  String tzReconStored(String label) =>
      _t('tz_recon_stored').replaceAll('{label}', label);

  // ── App Lock (C2) ──
  String get settingsSectionSecurity => _t('settings_section_security');
  String get applockToggleTitle => _t('applock_toggle_title');
  String get applockToggleSubtitle => _t('applock_toggle_subtitle');
  String get applockBiometricTitle => _t('applock_biometric_title');
  String get applockBiometricSubtitle => _t('applock_biometric_subtitle');
  String get applockChangePin => _t('applock_change_pin');
  String get applockSetTitle => _t('applock_set_title');
  String get applockSetSubtitle => _t('applock_set_subtitle');
  String get applockConfirmTitle => _t('applock_confirm_title');
  String get applockConfirmSubtitle => _t('applock_confirm_subtitle');
  String get applockMismatch => _t('applock_mismatch');
  String get applockEnterTitle => _t('applock_enter_title');
  String get applockWrong => _t('applock_wrong');
  String applockLockedWait(int seconds) =>
      _t('applock_locked_wait').replaceAll('{seconds}', '$seconds');
  String get applockForgot => _t('applock_forgot');
  String get applockForgotDialogTitle => _t('applock_forgot_dialog_title');
  String get applockForgotDialogBody => _t('applock_forgot_dialog_body');
  String get applockForgotConfirm => _t('applock_forgot_confirm');
  String get applockBiometricReason => _t('applock_biometric_reason');
  String get applockVerifyToDisable => _t('applock_verify_to_disable');
  String get applockChangeCurrent => _t('applock_change_current');

  // ── Tagihan (A1, Task 5.1) ──
  String get billsTitle => _t('bills_title');
  String get billsEmpty => _t('bills_empty');
  String get billsAdd => _t('bills_add');
  String get billsError => _t('bills_error');

  /// Label semantik pintu menu (⋮) di tiap baris daftar tagihan (Task 13).
  /// Pintu ini berdiri sendiri — tersedia untuk SEMUA tagihan, termasuk yang
  /// sudah tak bisa ditandai lunas lagi.
  String get billsActionsMenuA11y => _t('bills_actions_menu_a11y');
  String get billsStatusOverdue => _t('bills_status_overdue');
  String get billsStatusUpcoming => _t('bills_status_upcoming');
  String get billsStatusDone => _t('bills_status_done');
  String billsInstallmentProgress(int x, int n) => _t(
    'bills_installment_progress',
  ).replaceAll('{x}', '$x').replaceAll('{n}', '$n');

  // ── Form tagihan (A1, Task 5.2) ──
  String get billsFormAddTitle => _t('bills_form_add_title');
  String get billsFormEditTitle => _t('bills_form_edit_title');
  String get billsFormNameLabel => _t('bills_form_name_label');
  String get billsFormNameHint => _t('bills_form_name_hint');
  String get billsFormAmountLabel => _t('bills_form_amount_label');
  String get billsFormAmountHint => _t('bills_form_amount_hint');
  String get billsFormAmountDone => _t('bills_form_amount_done');
  String get billsFormCategoryLabel => _t('bills_form_category_label');
  String get billsFormDueDateLabel => _t('bills_form_due_date_label');
  String get billsFormDueDateHint => _t('bills_form_due_date_hint');
  String get billsFormRecurrenceLabel => _t('bills_form_recurrence_label');
  String get billsRecurrenceNone => _t('bills_recurrence_none');
  String get billsRecurrenceMonthly => _t('bills_recurrence_monthly');
  String get billsRecurrenceYearly => _t('bills_recurrence_yearly');
  String get billsFormTenorLabel => _t('bills_form_tenor_label');
  String get billsTenorUnlimited => _t('bills_tenor_unlimited');
  String get billsTenorCount => _t('bills_tenor_count');
  String get billsTenorEndDate => _t('bills_tenor_end_date');
  String get billsFormTenorCountLabel => _t('bills_form_tenor_count_label');
  String get billsFormTenorCountHint => _t('bills_form_tenor_count_hint');
  String get billsFormTenorEndDateLabel =>
      _t('bills_form_tenor_end_date_label');
  String get billsFormTenorEndDateHint => _t('bills_form_tenor_end_date_hint');
  String get billsFormFixedLabel => _t('bills_form_fixed_label');
  String get billsFormFixedHint => _t('bills_form_fixed_hint');

  /// Dipakai form tagihan saat `recurrence != monthly` — hint lama menjanjikan
  /// "bukan potong jatah harian kamu", dan itu tidak benar untuk tagihan
  /// non-bulanan.
  String get billsFormFixedHintNonMonthly =>
      _t('bills_form_fixed_hint_non_monthly');
  String get billsFormReminderLabel => _t('bills_form_reminder_label');
  String get billsReminderDefault => _t('bills_reminder_default');
  String get billsReminderD3 => _t('bills_reminder_d3');
  String get billsReminderD1 => _t('bills_reminder_d1');
  String get billsReminderDayOf => _t('bills_reminder_day_of');
  String get billsReminderOff => _t('bills_reminder_off');
  String get billsFormNotesLabel => _t('bills_form_notes_label');
  String get billsFormNotesOptional => _t('bills_form_notes_optional');
  String get billsFormNotesHint => _t('bills_form_notes_hint');
  String get billsFormRequired => _t('bills_form_required');
  String get billsFormErrorName => _t('bills_form_error_name');
  String get billsFormErrorAmount => _t('bills_form_error_amount');
  String get billsFormErrorCategory => _t('bills_form_error_category');
  String get billsFormErrorDueDate => _t('bills_form_error_due_date');
  String get billsFormErrorTenorCount => _t('bills_form_error_tenor_count');
  String get billsFormErrorTenorEndDate =>
      _t('bills_form_error_tenor_end_date');
  String get billsFormSaveFailed => _t('bills_form_save_failed');

  /// Tagihan berubah atau terhapus sejak form atau sheet-nya dibuka.
  String get billsChanged => _t('bills_changed');
  String get billsFormSaveTimeout => _t('bills_form_save_timeout');
  String get billsFormAmountReplaceHint => _t('bills_form_amount_replace_hint');

  // ── Tandai lunas (A1, Task 5.3) ──
  String get billsPaidTitle => _t('bills_paid_title');
  String get billsPaidAmountLabel => _t('bills_paid_amount_label');
  String billsPaidAmountNote(String amount) =>
      _t('bills_paid_amount_note').replaceAll('{amount}', amount);
  String get billsPaidDateLabel => _t('bills_paid_date_label');

  /// Mitigasi M1 (Task 7.4): dipakai saat kebutuhan tetap di anggaran masih
  /// nol, sehingga tak ada potongan di muka yang bisa menaungi tagihan ini.
  String get billsPaidFixedEmptyHint => _t('bills_paid_fixed_empty_hint');

  /// Sheet bayar, toggle TERKUNCI karena bentuk tagihan: `fixedExpenses`
  /// berbasis bulan, jadi tagihan tahunan/sekali-jalan tak pernah terwakili.
  /// Tak ada tindakan pengguna yang mengubah ini — jangan tawarkan jalan keluar.
  String get billsPaidFixedNonMonthlyHint =>
      _t('bills_paid_fixed_non_monthly_hint');

  /// Sheet bayar, toggle TERKUNCI karena flag tagihan mati. BEDA dari yang di
  /// atas: di sini pengguna PUNYA jalan keluar (nyalakan flag di form tagihan),
  /// jadi copy-nya menyebutkannya.
  String get billsPaidFixedNotFlaggedHint =>
      _t('bills_paid_fixed_not_flagged_hint');
  String get billsPaidOptOutLabel => _t('bills_paid_optout_label');
  String get billsPaidOptOutHint => _t('bills_paid_optout_hint');
  String get billsPaidSubmit => _t('bills_paid_submit');
  String get billsPaidErrorAmount => _t('bills_paid_error_amount');
  String get billsPaidFailed => _t('bills_paid_failed');

  // ── Snackbar hasil pembayaran + undo (A1, Task 5.4) ──
  /// Dipakai saat tagihan sudah tamat; kalau masih berjalan yang tampil
  /// [milestoneCopy].
  String get billsPaidDone => _t('bills_paid_done');
  String get billsUndo => _t('bills_undo');

  /// Undo ditolak karena tagihannya sudah berubah sejak dibayar.
  ///
  /// TERPISAH dari [billsUndoFailed] karena maknanya berbeda: yang itu
  /// mengajak mencoba lagi, yang ini justru tak boleh — mengulanginya takkan
  /// pernah berhasil. Copy-nya menyebut apa yang DIJAGA, bukan apa yang
  /// gagal.
  String get billsUndoStale => _t('bills_undo_stale');

  // ── Tile Tagihan di dashboard (A1, Task 7.1) ──
  /// Relatif jatuh tempo saat persis hari ini (bukan "Terlambat" — belum
  /// lewat; bukan `daysLeft(0)` — "0 hari lagi" janggal dibaca).
  String get billsDueToday => _t('bills_due_today');
  String billsUpcomingCount(int n) =>
      _t('bills_upcoming_count').replaceAll('{n}', '$n');

  // ── Gelombang perbaikan Tagihan (spec Rev 3 §6.2) ──
  String get billsFormAmountNote => _t('bills_form_amount_note');
  String get billsFormCategoryNote => _t('bills_form_category_note');

  /// Kategori gagal dimuat di form tagihan.
  ///
  /// SENGAJA bukan `billsError` ("Gagal memuat tagihan…"): di layar ini
  /// tagihannya baik-baik saja — yang gagal daftar kategorinya. Memakai copy
  /// tagihan di sini akan membingungkan pengguna yang sedang menatap form
  /// yang jelas-jelas terisi.
  String get billsFormCategoryLoadFailed =>
      _t('bills_form_category_load_failed');

  String billsFormDueDateMonthlyNote(int day) =>
      _t('bills_form_due_date_monthly_note').replaceAll('{day}', '$day');

  /// [month] adalah nama bulan yang SUDAH dilokalkan (`DateFormat('MMMM')`),
  /// bukan angka. Urutan `{day}`/`{month}` sengaja berbeda antara ID dan EN.
  String billsFormDueDateYearlyNote(int day, String month) => _t(
    'bills_form_due_date_yearly_note',
  ).replaceAll('{day}', '$day').replaceAll('{month}', month);

  String get billsTenorUnlimitedNote => _t('bills_tenor_unlimited_note');
  String get billsTenorCountNote => _t('bills_tenor_count_note');
  String get billsTenorEndDateNote => _t('bills_tenor_end_date_note');

  /// Hanya untuk `n >= 2` — nilai 0/1/3 punya kunci chipnya sendiri supaya
  /// bentuk jamak sisi EN tetap benar ("1 day before", bukan "1 days before").
  String billsReminderNDaysBefore(int n) =>
      _t('bills_reminder_n_days_before').replaceAll('{n}', '$n');

  String get billsReminderCustomLabel => _t('bills_reminder_custom_label');

  /// [n] selalu >= 1 — pemanggil tak pernah menggambar barisnya saat selisih 0.
  ///
  /// `n == 1` memakai kunci terpisah, bukan kunci berplaceholder: sisi EN
  /// "You paid 1 days early." salah, dan bayar sehari lebih awal justru kasus
  /// paling umum — bukan kasus tepi yang boleh dibulatkan. Pola ini sama
  /// dengan yang dipakai chip pengingat ([billsReminderNDaysBefore]).
  String billsPaidDateEarly(int n) => n == 1
      ? _t('bills_paid_date_early_one')
      : _t('bills_paid_date_early').replaceAll('{n}', '$n');

  String billsPaidDateLate(int n) => n == 1
      ? _t('bills_paid_date_late_one')
      : _t('bills_paid_date_late').replaceAll('{n}', '$n');

  String get billsFormDiscardTitle => _t('bills_form_discard_title');
  String get billsFormDiscardBody => _t('bills_form_discard_body');
  String get billsFormDiscardConfirm => _t('bills_form_discard_confirm');
  String get billsFormDiscardCancel => _t('bills_form_discard_cancel');

  String get billsFixedHelpTitle => _t('bills_fixed_help_title');
  String get billsFixedHelpBody1 => _t('bills_fixed_help_body_1');
  String get billsFixedHelpBody2 => _t('bills_fixed_help_body_2');
  String get billsFixedHelpLockedTitle => _t('bills_fixed_help_locked_title');
  String get billsFixedHelpLockedBody => _t('bills_fixed_help_locked_body');

  /// Label pembaca layar untuk tombol (?). Nilainya kebetulan sama dengan
  /// [billsFixedHelpTitle], tapi kuncinya terpisah: yang satu dibaca mata,
  /// yang satu dibaca pembaca layar, dan keduanya bisa berubah sendiri-sendiri.
  String get billsFixedHelpA11y => _t('bills_fixed_help_a11y');

  // ── Sheet aksi + dialog hapus tagihan (Task 14) ──
  String get billsActionEdit => _t('bills_action_edit');
  String get billsActionDelete => _t('bills_action_delete');
  String billsDeleteTitle(String name) =>
      _t('bills_delete_title').replaceAll('{name}', name);

  /// Isi dialog hapus untuk tagihan yang BELUM pernah dibayar.
  ///
  /// Terpisah dari [billsDeleteBodyPaid] karena kalimat soal riwayat hanya
  /// benar kalau riwayatnya ada — menjanjikan "pembayaranmu tetap tersimpan"
  /// pada tagihan tanpa pembayaran justru menimbulkan pertanyaan.
  String get billsDeleteBodyClean => _t('bills_delete_body_clean');
  String get billsDeleteBodyPaid => _t('bills_delete_body_paid');
  String get billsDeleteConfirm => _t('bills_delete_confirm');

  // ── Kanal galat tulis di daftar (§2.6) ──
  /// Gagal hapus tagihan — dipicu `state.actionFailure` di
  /// `bills_list_page.dart`, satu-satunya permukaan untuk aksi ini.
  String get billsDeleteFailed => _t('bills_delete_failed');

  /// Gagal batalkan pembayaran (undo) — snackbar "Urungkan" tak punya
  /// permukaan lain di atasnya, jadi kegagalannya HARUS berbicara di sini.
  String get billsUndoFailed => _t('bills_undo_failed');

  // ── Baris uang terikat / sisa aman di kartu saldo (P1, Task 7.2c) ──
  /// Frasa horizon varian B & C — menandai HORIZON waktu (kini → gajian),
  /// bukan nama besaran baru. Sengaja SENTENCE CASE: register eyebrow
  /// mono-UPPERCASE sudah dipakai kartu untuk "SALDO TERKINI" dan di aplikasi
  /// ini menandakan "nama besaran". Lihat catatan "risiko tiga-nama" di
  /// TiedMoneyRow — jangan kembalikan ke huruf besar semua.
  String get dashboardTiedEyebrow => _t('dashboard_tied_eyebrow');

  /// Frasa horizon varian A (semua tagihan sudah dianggarkan) — di varian ini
  /// tidak ada besaran turunan yang ditampilkan, jadi frasanya sendiri yang
  /// menyebut subjeknya. Sentence case, alasan sama seperti di atas.
  String get dashboardTiedEyebrowInfo => _t('dashboard_tied_eyebrow_info');
  String get dashboardTiedSafeLabel => _t('dashboard_tied_safe_label');
  String get dashboardTiedDetailFlexible =>
      _t('dashboard_tied_detail_flexible');
  String get dashboardTiedDetailBudgeted =>
      _t('dashboard_tied_detail_budgeted');
  String get dashboardTiedInfoSuffix => _t('dashboard_tied_info_suffix');
  String get dashboardTiedNegativeHint => _t('dashboard_tied_negative_hint');
  String get dashboardTiedNegativeHintSpending =>
      _t('dashboard_tied_negative_hint_spending');
  String get dashboardTiedNudge => _t('dashboard_tied_nudge');

  // ── Halaman `/consistency` (Task 12) ──
  String get consistencyTitle => _t('consistency_title');
  String get consistencyDaysLabel => _t('consistency_days_label');
  String get consistencyTodayDone => _t('consistency_today_done');
  String get consistencyTodayPending => _t('consistency_today_pending');
  String get consistencyTodayMarked => _t('consistency_today_marked');
  String get consistencyTodayAnomaly => _t('consistency_today_anomaly');
  String get consistencyCtaNoSpend => _t('consistency_cta_no_spend');
  String get consistencyLongest => _t('consistency_longest');
  String get consistencyGraceLeft => _t('consistency_grace_left');
  String get consistencyEmpty => _t('consistency_empty');
  String get consistencyError => _t('consistency_error');
  String get consistencyRetry => _t('consistency_retry');
  String consistencySurvivalDays(int days) =>
      _t('consistency_survival_days').replaceAll('{days}', '$days');
  String get consistencyUndo => _t('consistency_undo');
  String get consistencyMarkedSnack => _t('consistency_marked_snack');
  String get consistencyMarkFailed => _t('consistency_mark_failed');
  String get consistencyRulesTitle => _t('consistency_rules_title');
  String get consistencyRulesBody => _t('consistency_rules_body');
  String get consistencyRulesA11y => _t('consistency_rules_a11y');

  // ── Kalender konsistensi — label Semantics per petak (Task 13) ──
  String get consistencyCellBeforeStart => _t('consistency_cell_before_start');
  String get consistencyCellRecorded => _t('consistency_cell_recorded');
  String get consistencyCellMarkedNihil => _t('consistency_cell_marked_nihil');
  String get consistencyCellGraceUsed => _t('consistency_cell_grace_used');
  String get consistencyCellMissed => _t('consistency_cell_missed');
  String get consistencyCellToday => _t('consistency_cell_today');
  String get consistencyCellFuture => _t('consistency_cell_future');
  String consistencyCellSemantics(String date, String status) => _t(
    'consistency_cell_semantics',
  ).replaceAll('{date}', date).replaceAll('{status}', status);

  // ── Kartu sore di dashboard (Task 17, spec §9.2) ──
  String get consistencyEveningTitle => _t('consistency_evening_title');
  String get consistencyEveningTitleSurvival =>
      _t('consistency_evening_title_survival');
  String get consistencyEveningRecord => _t('consistency_evening_record');

  // ── Kartu pengakuan saat sebuah ruas terhenti (Task 14, spec §8.5) ──
  //
  // Yang disebut adalah panjang ruas yang BENAR-BENAR dicapai, bukan angka
  // nol. Perayaannya sendiri memakai key kanonik [milestoneCopy] yang sudah
  // ada — tidak ada key perayaan baru di sini.
  String consistencyBreakTitle(int days) =>
      _t('consistency_break_title').replaceAll('{days}', '$days');
  String get consistencyBreakBody => _t('consistency_break_body');
  String get consistencyBreakOk => _t('consistency_break_ok');

  // ── Pengingat harian (Task 15, spec §7.2) ──
  //
  // Teks ini dipakai di LUAR widget tree (penjadwalan lokal), jadi ia dibaca
  // lewat `delegateFor(...).load(...)` — bukan `AppLocalizations.of(context)`.
  // Nadanya sengaja bertanya netral tanpa menuntut: spec §7.4 melarang keras
  // notifikasi bernada kecemasan ("streak kamu akan hilang!").
  String get notificationDailyTitle => _t('notification_daily_title');
  String get notificationDailyBody => _t('notification_daily_body');

  // ── Challenge — kartu utama aktif/lewat target (Task 14) ──
  String get challengeBarStateSafe => _t('challenge_bar_state_safe');
  String get challengeBarStateCaution => _t('challenge_bar_state_caution');
  String get challengeBarStateOver => _t('challenge_bar_state_over');
  String challengeBarSemantics(int percent) =>
      _t('challenge_bar_semantics').replaceAll('{percent}', '$percent');
  String challengeCardRemainingOf(String target) =>
      _t('challenge_card_remaining_of').replaceAll('{target}', target);
  String challengeCardOverOf(String target) =>
      _t('challenge_card_over_of').replaceAll('{target}', target);
  String challengeCardDailyHint(String amount) =>
      _t('challenge_card_daily_hint').replaceAll('{amount}', amount);
  String get challengeCardOverHint => _t('challenge_card_over_hint');
  String challengeCardExcluded(String amount) =>
      _t('challenge_card_excluded').replaceAll('{amount}', amount);
  String get challengeCardChangeCategory =>
      _t('challenge_card_change_category');

  // ── Challenge — kartu hasil & enam kartu kosong (Task 15) ──
  String get challengeResultEyebrow => _t('challenge_result_eyebrow');
  String get challengeResultDismiss => _t('challenge_result_dismiss');
  String get challengeEmptyDisabledTitle =>
      _t('challenge_empty_disabled_title');
  String get challengeEmptyDisabledBody => _t('challenge_empty_disabled_body');
  String get challengeEmptyEnableButton => _t('challenge_empty_enable_button');
  String get challengeEmptyNotEnoughDataTitle =>
      _t('challenge_empty_not_enough_data_title');
  String get challengeEmptyNotEnoughDataBody =>
      _t('challenge_empty_not_enough_data_body');
  String get challengeEmptyOutOfWindowFirstTitle =>
      _t('challenge_empty_out_of_window_first_title');
  String get challengeEmptyOutOfWindowFirstBody =>
      _t('challenge_empty_out_of_window_first_body');
  String get challengeEmptyOutOfWindowTitle =>
      _t('challenge_empty_out_of_window_title');
  String get challengeEmptyOutOfWindowBody =>
      _t('challenge_empty_out_of_window_body');
  String get challengeEmptySettledTitle => _t('challenge_empty_settled_title');
  String get challengeEmptySettledBody => _t('challenge_empty_settled_body');
  String get challengeEmptyHeldTitle => _t('challenge_empty_held_title');
  String get challengeEmptyHeldBody => _t('challenge_empty_held_body');
  String get challengeEmptyBudgetNotSetTitle =>
      _t('challenge_empty_budget_not_set_title');
  String get challengeEmptyBudgetNotSetBody =>
      _t('challenge_empty_budget_not_set_body');

  // ── Halaman `/challenge` (Task 16) ──
  String get challengePageTitle => _t('challenge_page_title');
  String get challengeError => _t('challenge_error');
  String get challengeRetry => _t('challenge_retry');
  String get challengeActionFailed => _t('challenge_action_failed');
  String get challengeHistoryTitle => _t('challenge_history_title');
  String get challengeHistoryHeld => _t('challenge_history_held');
  String get challengeHistorySkipped => _t('challenge_history_skipped');
  String get challengeResultPlaceholderAchieved =>
      _t('challenge_result_placeholder_achieved');
  String get challengeResultPlaceholderMissed =>
      _t('challenge_result_placeholder_missed');

  // ── Task 18 — bank kalimat lokal (8 per status × 3 status) ──
  // Active (sedang berjalan)
  String get challengeBankActive1 => _t('challenge_bank_active_1');
  String get challengeBankActive2 => _t('challenge_bank_active_2');
  String get challengeBankActive3 => _t('challenge_bank_active_3');
  String get challengeBankActive4 => _t('challenge_bank_active_4');
  String get challengeBankActive5 => _t('challenge_bank_active_5');
  String get challengeBankActive6 => _t('challenge_bank_active_6');
  String get challengeBankActive7 => _t('challenge_bank_active_7');
  String get challengeBankActive8 => _t('challenge_bank_active_8');

  // Achieved (berhasil)
  String get challengeBankAchieved1 => _t('challenge_bank_achieved_1');
  String get challengeBankAchieved2 => _t('challenge_bank_achieved_2');
  String get challengeBankAchieved3 => _t('challenge_bank_achieved_3');
  String get challengeBankAchieved4 => _t('challenge_bank_achieved_4');
  String get challengeBankAchieved5 => _t('challenge_bank_achieved_5');
  String get challengeBankAchieved6 => _t('challenge_bank_achieved_6');
  String get challengeBankAchieved7 => _t('challenge_bank_achieved_7');
  String get challengeBankAchieved8 => _t('challenge_bank_achieved_8');

  // Missed (lewat)
  String get challengeBankMissed1 => _t('challenge_bank_missed_1');
  String get challengeBankMissed2 => _t('challenge_bank_missed_2');
  String get challengeBankMissed3 => _t('challenge_bank_missed_3');
  String get challengeBankMissed4 => _t('challenge_bank_missed_4');
  String get challengeBankMissed5 => _t('challenge_bank_missed_5');
  String get challengeBankMissed6 => _t('challenge_bank_missed_6');
  String get challengeBankMissed7 => _t('challenge_bank_missed_7');
  String get challengeBankMissed8 => _t('challenge_bank_missed_8');

  String get challengeCandidateTitle => _t('challenge_candidate_title');
  String get challengeCandidateSubtitle => _t('challenge_candidate_subtitle');
  String challengeCandidateAverageToTarget(String baseline, String target) =>
      _t(
        'challenge_candidate_average_to_target',
      ).replaceAll('{baseline}', baseline).replaceAll('{target}', target);
  String challengeCandidateAlreadySpent(String amount) =>
      _t('challenge_candidate_already_spent').replaceAll('{amount}', amount);
  String get challengeCandidateSubmit => _t('challenge_candidate_submit');
  String get challengeRulesTitle => _t('challenge_rules_title');
  String get challengeRulesBody => _t('challenge_rules_body');
  String get challengeRulesExcludedNote => _t('challenge_rules_excluded_note');
  String get challengeRulesSkipAction => _t('challenge_rules_skip_action');
  String get challengeRulesSkipConfirmTitle =>
      _t('challenge_rules_skip_confirm_title');
  String get challengeRulesSkipConfirmBody =>
      _t('challenge_rules_skip_confirm_body');
  String get challengeRulesSkipConfirmConfirm =>
      _t('challenge_rules_skip_confirm_confirm');
  String get challengeRulesA11y => _t('challenge_rules_a11y');

  // ── Task 17 — tile bento & sakelar Pengaturan ──
  String get challengeTileOff => _t('challenge_tile_off');
  String challengeTileActive(String category, String amount) => _t(
    'challenge_tile_active',
  ).replaceAll('{category}', category).replaceAll('{amount}', amount);
  String challengeTileOver(String category, String amount) => _t(
    'challenge_tile_over',
  ).replaceAll('{category}', category).replaceAll('{amount}', amount);
  String get challengeTileHeld => _t('challenge_tile_held');
  String get challengeTileWindow => _t('challenge_tile_window');
  String get challengeTileNoData => _t('challenge_tile_no_data');
  String get challengeTileBudget => _t('challenge_tile_budget');
  String get challengeDisableConfirmTitle =>
      _t('challenge_disable_confirm_title');
  String get challengeDisableConfirmBody =>
      _t('challenge_disable_confirm_body');
  String get challengeDisableConfirmCta => _t('challenge_disable_confirm_cta');
  String get challengeSettingsLabel => _t('challenge_settings_label');
  String get challengeSettingsSub => _t('challenge_settings_sub');

  // ── A3 Bagi Tagihan — teks share (spec §5.1) ──
  // V17 — substitusi placeholder SATU-LINTASAN: nilai yang disisipkan (nama,
  // item, judul pengguna) tak pernah dipindai ulang, jadi nama item berisi
  // "{names}" tak ikut terganti. Dipakai SEMUA getter A3 berplaceholder.
  static final _placeholderA3 = RegExp(r'\{(\w+)\}');
  String _isi(String key, Map<String, String> nilai) =>
      _t(key).replaceAllMapped(_placeholderA3, (m) => nilai[m[1]] ?? m[0]!);

  String get splitMe => _t('split_me');
  String get splitSharePaidTag => _t('split_share_paid_tag');
  String splitShareTotal(String amount) =>
      _isi('split_share_total', {'amount': amount});
  String splitShareEqualHeader(String amount, int n) =>
      _isi('split_share_equal_header', {'amount': amount, 'n': '$n'});
  String splitSharePerPerson(String amount) =>
      _isi('split_share_per_person', {'amount': amount});
  String splitShareFeesIncluded(String parts) =>
      _isi('split_share_fees_included', {'parts': parts});
  String splitShareDiscountOnly(String amount) =>
      _isi('split_share_discount_only', {'amount': amount});
  String get splitShareOverride => _t('split_share_override');
  String splitSharePaidBy(String name) =>
      _isi('split_share_paid_by', {'name': name});
  String splitShareFeeTax(String p) => _isi('split_share_fee_tax', {'p': p});
  String splitShareFeeService(String p) =>
      _isi('split_share_fee_service', {'p': p});
  String splitShareFeeDiscount(String amount) =>
      _isi('split_share_fee_discount', {'amount': amount});
  String splitDefaultTitle(String date) =>
      _isi('split_default_title', {'date': date});
  String get splitListAnd => _t('split_list_and');
  String get splitShareUntitled => _t('split_share_untitled');

  // ── A3 Bagi Tagihan — UI (Task 16). V17: placeholder lewat `_isi` (satu-lintasan). ──
  String get splitListTitle => _t('split_list_title');
  String get splitNew => _t('split_new');
  String get splitEmptyBody => _t('split_empty_body');
  String get splitEmptyCta => _t('split_empty_cta');
  String get splitBadgeRecorded => _t('split_badge_recorded');
  String get splitBadgeUnrecorded => _t('split_badge_unrecorded');
  String get splitBadgeNewer => _t('split_badge_newer');
  String get splitBadgeCorrupt => _t('split_badge_corrupt');
  String splitRowShare(String amount) =>
      _isi('split_row_share', {'amount': amount});
  String splitMonthCount(int n) => _isi('split_month_count', {'n': '$n'});
  String splitMonthYourShare(String amount) =>
      _isi('split_month_your_share', {'amount': amount});
  String splitMonthCovered(String amount) =>
      _isi('split_month_covered', {'amount': amount});
  String splitMonthUnrecorded(String amount) =>
      _isi('split_month_unrecorded', {'amount': amount});
  String get splitEditorTitleNew => _t('split_editor_title_new');
  String get splitEditorTitleEdit => _t('split_editor_title_edit');
  String get splitModeEqual => _t('split_mode_equal');
  String get splitModeItemized => _t('split_mode_itemized');
  String get splitAddPerson => _t('split_add_person');
  String get splitMeSharing => _t('split_me_sharing');
  String splitPayerRow(String name) => _isi('split_payer_row', {'name': name});
  String get splitPayerSheetTitle => _t('split_payer_sheet_title');
  String get splitTotalOnReceipt => _t('split_total_on_receipt');
  String get splitAddItem => _t('split_add_item');
  String get splitItemUnassigned => _t('split_item_unassigned');
  String splitItemAssignSemantics(String item, String names) =>
      _isi('split_item_assign_semantics', {'item': item, 'names': names});
  String get splitTaxLabel => _t('split_tax_label');
  String get splitServiceLabel => _t('split_service_label');
  String get splitDiscountLabel => _t('split_discount_label');
  String get splitOverrideInactive => _t('split_override_inactive');
  String get splitUseAutoTotal => _t('split_use_auto_total');
  String get splitOverrideWarning => _t('split_override_warning');
  String get splitPercentHint => _t('split_percent_hint');
  String get splitTitleLabel => _t('split_title_label');
  String get splitDateLabel => _t('split_date_label');
  String get splitDateMovesRecord => _t('split_date_moves_record');
  String get splitYourShare => _t('split_your_share');
  String get splitSeeResult => _t('split_see_result');
  String get splitDiscardTitle => _t('split_discard_title');
  String get splitDiscardBody => _t('split_discard_body');
  String get splitDiscardConfirm => _t('split_discard_confirm');
  // V25 — batas diisi dari konstanta (kSplitMax*), tak pernah ditulis di JSON.
  String splitLimitPeople(int n) => _isi('split_limit_people', {'n': '$n'});
  String splitLimitItems(int n) => _isi('split_limit_items', {'n': '$n'});
  String splitInvalidMore(int n) => _isi('split_invalid_more', {'n': '$n'});
  String get splitInvalidTooFewPeople => _t('split_invalid_too_few_people');
  String get splitInvalidNoSharer => _t('split_invalid_no_sharer');
  String get splitInvalidEmptyItems => _t('split_invalid_empty_items');
  String get splitInvalidUnassignedItem => _t('split_invalid_unassigned_item');
  String splitInvalidItemAmount(String min, String max) =>
      _isi('split_invalid_item_amount', {'min': min, 'max': max});
  String get splitInvalidTax => _t('split_invalid_tax');
  String get splitInvalidService => _t('split_invalid_service');
  String get splitInvalidDiscount => _t('split_invalid_discount');
  String splitInvalidSubtotal(String amount) =>
      _isi('split_invalid_subtotal', {'amount': amount});
  String get splitInvalidTotalEmpty => _t('split_invalid_total_empty');
  String splitInvalidTotalLarge(String amount) =>
      _isi('split_invalid_total_large', {'amount': amount});
  String splitInvalidSharerWithoutItem(String name) =>
      _isi('split_invalid_sharer_without_item', {'name': name});
  String splitInvalidTotalBelowSharers(int n) =>
      _isi('split_invalid_total_below_sharers', {'n': '$n'});
  String splitNameSameAsYou(String name) =>
      _isi('split_name_same_as_you', {'name': name});
  String get splitNameNoText => _t('split_name_no_text');
  String splitShareFriend(String number) =>
      _isi('split_share_friend', {'number': number});
  String splitNameDuplicate(String name) =>
      _isi('split_name_duplicate', {'name': name});
  String splitActionRemoveFriend(String name) =>
      _isi('split_action_remove_friend', {'name': name});
  String get splitActionStopSharing => _t('split_action_stop_sharing');
  String splitYouCovered(String amount) =>
      _isi('split_you_covered', {'amount': amount});
  String get splitYouNotSharing => _t('split_you_not_sharing');
  String get splitTextTooLong => _t('split_text_too_long');
  String get splitSessionExpired => _t('split_session_expired');
  String splitE8Body(String zero, String amount) =>
      _isi('split_e8_body', {'zero': zero, 'amount': amount});
  String get splitE8Delete => _t('split_e8_delete');
  String get splitE8Cancel => _t('split_e8_cancel');
  String get splitSaveFailed => _t('split_save_failed');
  String get splitNameSheetTitle => _t('split_name_sheet_title');
  String get splitNameHint => _t('split_name_hint');
  String get splitNameSuggestions => _t('split_name_suggestions');
  String get splitAddConfirm => _t('split_add_confirm');
  String get splitItemSheetTitle => _t('split_item_sheet_title');
  String get splitItemSheetTitleEdit => _t('split_item_sheet_title_edit');
  String get splitItemNameHint => _t('split_item_name_hint');
  String get splitItemNameExample => _t('split_item_name_example');
  String get splitItemAmountLabel => _t('split_item_amount_label');
  String get splitItemDelete => _t('split_item_delete');
  String splitItemAmountInvalid(String min, String max) =>
      _isi('split_item_amount_invalid', {'min': min, 'max': max});
  String get splitDetailTitle => _t('split_detail_title');
  String splitPaidByMeNote(String amount) =>
      _isi('split_paid_by_me_note', {'amount': amount});
  String splitRecordedRow(String category) =>
      _isi('split_recorded_row', {'category': category});
  String get splitRecordMyShare => _t('split_record_my_share');
  String get splitAlreadyRecorded => _t('split_already_recorded');
  String get splitRecordedDone => _t('split_recorded_done');
  String get splitRecordCategory => _t('split_record_category');
  String get splitRecordDateNote => _t('split_record_date_note');
  String get splitRecordSave => _t('split_record_save');
  String get splitMenuEdit => _t('split_menu_edit');
  String get splitMenuDelete => _t('split_menu_delete');
  String get splitDeleteTitle => _t('split_delete_title');
  String splitDeleteAlsoRecord(String amount) =>
      _isi('split_delete_also_record', {'amount': amount});
  String get splitDeleted => _t('split_deleted');
  String get splitUndo => _t('split_undo');
  String get splitDeleteFailed => _t('split_delete_failed');
  String get splitUnopenableNewer => _t('split_unopenable_newer');
  String get splitUnopenableCorrupt => _t('split_unopenable_corrupt');
  String get splitNotFound => _t('split_not_found');
  String get splitShare => _t('split_share');
  String get splitShareSendText => _t('split_share_send_text');
  String get splitShareSendImage => _t('split_share_send_image');
  String get splitShareCopy => _t('split_share_copy');
  String get splitShareCopied => _t('split_share_copied');
  String get splitPreviewTitle => _t('split_preview_title');
  String get splitPreviewSend => _t('split_preview_send');
  String get splitPreviewCompactNote => _t('split_preview_compact_note');
  String get splitImageFailed => _t('split_image_failed');
  String get splitShareTextFailed => _t('split_share_text_failed');
  String get txSplitChip => _t('tx_split_chip');
  String txSplitLockedNote(String title) =>
      _isi('tx_split_locked_note', {'title': title});
  String get txSplitOriginUnopenable => _t('tx_split_origin_unopenable');
  String get logoutPendingTitle => _t('logout_pending_title');
  String get logoutPendingBody => _t('logout_pending_body');
  String get logoutPendingWait => _t('logout_pending_wait');
  String get logoutPendingLeave => _t('logout_pending_leave');
  // Rev 12
  String get splitListLoadFailed => _t('split_list_load_failed');
  String get splitRestoreLoading => _t('split_restore_loading');
  String get splitRestoreFailed => _t('split_restore_failed');
  String get splitRestoreRetry => _t('split_restore_retry');
  String get splitLoadFailed => _t('split_load_failed');
  String get splitUndoFailed => _t('split_undo_failed');
  String get splitDeletePermanent => _t('split_delete_permanent');
  String splitZeroShareWarning(String amount) =>
      _isi('split_zero_share_warning', {'amount': amount});
  String get logoutPendingRetry => _t('logout_pending_retry');
  String get dataPendingTitle => _t('data_pending_title');
  String get dataPendingBody => _t('data_pending_body');
  String get dataPendingRetry => _t('data_pending_retry');
  String get dataPendingSignOut => _t('data_pending_sign_out');
  String get signOutInProgress => _t('sign_out_in_progress');
  String get deletionFinalizing => _t('deletion_finalizing');
  String get deletionFinalized => _t('deletion_finalized');
  String get deletionPendingChecking => _t('deletion_pending_checking');
  String get deletionPendingUnknownTitle =>
      _t('deletion_pending_unknown_title');
  String get deletionPendingUnknownBody => _t('deletion_pending_unknown_body');
  String get deletionPendingIncompleteTitle =>
      _t('deletion_pending_incomplete_title');
  String get deletionPendingIncompleteBody =>
      _t('deletion_pending_incomplete_body');
  String get deletionPendingRetry => _t('deletion_pending_retry');
  String get deletionPendingRedo => _t('deletion_pending_redo');
  String get deletionPendingRelease => _t('deletion_pending_release');
  String get deletionPendingReleaseTitle =>
      _t('deletion_pending_release_title');
  String get deletionPendingReleaseBody => _t('deletion_pending_release_body');
  String get deletionPendingReleaseFailed =>
      _t('deletion_pending_release_failed');
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate([this._locale]);

  final Locale? _locale;

  static const _supported = ['id', 'en'];

  @override
  bool isSupported(Locale locale) => _supported.contains(locale.languageCode);

  @override
  Future<AppLocalizations> load(Locale locale) async {
    final raw = await rootBundle.loadString(
      'assets/translations/${locale.languageCode}.json',
    );
    final map = Map<String, String>.from(
      (jsonDecode(raw) as Map<String, dynamic>).map(
        (k, v) => MapEntry(k, v.toString()),
      ),
    );
    return AppLocalizations(locale, map);
  }

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => old._locale != _locale;
}
