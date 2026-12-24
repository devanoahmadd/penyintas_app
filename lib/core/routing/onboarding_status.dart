/// Status gate onboarding, dari data lokal + jawaban server (`OnboardingGate`).
enum OnboardingStatus {
  /// Server menjawab: profilnya memang belum ada.
  needsProfile,

  /// Profil ada; server menjawab: budgetnya memang belum ada.
  needsBudget,
  done,

  /// Lokal belum lengkap dan server BELUM menjawab. Form onboarding tidak boleh
  /// terbuka: isiannya akan menimpa data cloud yang belum sempat terbaca.
  unknown,
}
