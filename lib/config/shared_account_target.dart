/// Both normal and admin entry use the same user-selected main project.
const mainAccountProjectRef = 'suopuhgtwyqkpupzvdng';

bool isMainAccountProject(String value) {
  final uri = Uri.tryParse(value.trim());
  return uri != null &&
      uri.scheme == 'https' &&
      uri.host == '$mainAccountProjectRef.supabase.co' &&
      uri.userInfo.isEmpty &&
      !uri.hasQuery &&
      !uri.hasFragment &&
      !uri.hasPort &&
      (uri.path.isEmpty || uri.path == '/');
}
