import 'package:flutter/material.dart';

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            const SizedBox(height: 20),
            // Avatar
            CircleAvatar(
              radius: 48,
              backgroundColor: Colors.black,
              child: const Icon(Icons.person, size: 48, color: Colors.white),
            ),
            const SizedBox(height: 16),
            const Text(
              'Guest User',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.black,
              ),
            ),
            const Text(
              'guest@cado.app',
              style: TextStyle(fontSize: 13, color: Colors.black45),
            ),
            const SizedBox(height: 28),
            // Profile Menu Items
            _ProfileTile(
              icon: Icons.location_on_outlined,
              label: 'My Addresses',
            ),
            _ProfileTile(icon: Icons.history, label: 'Order History'),
            _ProfileTile(
              icon: Icons.notifications_outlined,
              label: 'Notifications',
            ),
            _ProfileTile(icon: Icons.help_outline, label: 'Help & Support'),
            _ProfileTile(
              icon: Icons.logout,
              label: 'Logout',
              isDestructive: true,
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isDestructive;

  const _ProfileTile({
    required this.icon,
    required this.label,
    this.isDestructive = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.black12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: ListTile(
        leading: Icon(
          icon,
          color: isDestructive ? Colors.red : Colors.black,
          size: 22,
        ),
        title: Text(
          label,
          style: TextStyle(
            color: isDestructive ? Colors.red : Colors.black,
            fontWeight: FontWeight.w500,
            fontSize: 14,
          ),
        ),
        trailing: const Icon(Icons.chevron_right, color: Colors.black26),
        onTap: () {},
      ),
    );
  }
}
