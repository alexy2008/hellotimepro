import 'package:flutter/widgets.dart';
import 'account_capsules.dart';

class MeFavoritesPage extends StatelessWidget {
  const MeFavoritesPage({super.key});
  @override
  Widget build(BuildContext context) => const AccountCapsules(favorites: true);
}
