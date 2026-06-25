import 'package:flutter/material.dart';
import '../screens/location_picker_screen.dart';

class TopBar extends StatelessWidget implements PreferredSizeWidget {
  final String location;
  final ValueChanged<String> onLocationChanged;

  const TopBar({
    super.key,
    required this.location,
    required this.onLocationChanged,
  });

  @override
  Size get preferredSize => const Size.fromHeight(60);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      backgroundColor: Colors.white,
      elevation: 1,
      shadowColor: Colors.black12,
      leading: GestureDetector(
        onTap: () async {
          final result = await showModalBottomSheet<String>(
            context: context,
            isScrollControlled: true,
            backgroundColor: Colors.transparent,
            builder: (_) => const LocationPickerSheet(),
          );
          if (result != null && result.isNotEmpty) {
            onLocationChanged(result);
          }
        },
        child: Padding(
          padding: const EdgeInsets.only(left: 12),
          child: Row(
            children: [
              const Icon(Icons.location_on, color: Colors.black, size: 18),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  location,
                  style: const TextStyle(
                    color: Colors.black,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const Icon(
                Icons.keyboard_arrow_down,
                color: Colors.black54,
                size: 16,
              ),
            ],
          ),
        ),
      ),
      leadingWidth: 200,
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 16),
          child: Center(
            child: Text(
              'cado',
              style: const TextStyle(
                color: Colors.black,
                fontSize: 22,
                fontWeight: FontWeight.bold,
                letterSpacing: 4,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
