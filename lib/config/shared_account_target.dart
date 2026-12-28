/// Both normal and admin entry use the same user-selected main project.
const mainAccountProjectRef = 'suopuhgtwyqkpupzvdng';

/// Testing-only project. Normal builds never reach it; see
/// [allowTestAccountTarget] for the explicit demo-build opt-in.
const testAccountProjectRef = 'zbwntspdecngnicllwlw';

/// Build-time define that points a dedicated demo APK at the test project.
///
/// Unset (the default) keeps startup locked to [mainAccountProjectRef]. The
/// flag is not a runtime setting: it is fixed when the APK is compiled.
const allowTestAccountTargetDefine = 'SMARTHATCH_ALLOW_TEST_TARGET';

/// Resolved opt-in flag for this build.
///
/// Logic takes the value as a parameter so tests inject both modes instead of
/// depending on how the test binary was compiled.
const allowTestAccountTarget = bool.fromEnvironment(
  allowTestAccountTargetDefine,
  defaultValue: false,
);

bool isMainAccountProject(String value) =>
    _isExactProjectUrl(value, mainAccountProjectRef);

bool isTestAccountProject(String value) =>
    _isExactProjectUrl(value, testAccountProjectRef);

/// Startup acceptance rule: MAIN always, TEST only in an opted-in build.
///
/// Anything else fails closed, including URLs that are merely similar to
/// either project.
bool isAllowedAccountProject(
  String value, {
  required bool allowTestTarget,
}) =>
    isMainAccountProject(value) ||
    (allowTestTarget && isTestAccountProject(value));

bool _isExactProjectUrl(String value, String projectRef) {
  final uri = Uri.tryParse(value.trim());
  return uri != null &&
      uri.scheme == 'https' &&
      uri.host == '$projectRef.supabase.co' &&
      uri.userInfo.isEmpty &&
      !uri.hasQuery &&
      !uri.hasFragment &&
      !uri.hasPort &&
      (uri.path.isEmpty || uri.path == '/');
}
