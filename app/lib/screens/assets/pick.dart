import '../../ui/frame.dart';
import 'scan.dart';

/// Chooses one asset and gives back its number.
class PickAsset extends StatelessWidget {
  const PickAsset({super.key, this.at = ''});
  final String at;
  @override
  Widget build(BuildContext context) => AssetPick('Which asset?', (a) async => leave(context, a.id), at: at);
}
