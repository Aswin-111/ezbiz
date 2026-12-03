import 'package:flutter/material.dart';

/// One-line customer bar shown instead of [CustomerInfoCard] while the item
/// search has focus and the keyboard is open (tall keyboards leave no room
/// for the full card). Tap to expand the card again.
class CustomerBar extends StatelessWidget {
  final String name;
  final VoidCallback onTap;

  const CustomerBar({super.key, required this.name, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      child: Material(
        color: const Color(0xFF6C63FF),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          key: const Key('customer-bar'),
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(children: [
              const Icon(Icons.person_outline, color: Colors.white, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 15)),
              ),
              const Icon(Icons.expand_more, color: Colors.white),
            ]),
          ),
        ),
      ),
    );
  }
}
