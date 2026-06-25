import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'widgets/top_bar.dart';
import 'widgets/bottom_nav.dart';
import 'pages/orders_page.dart';
import 'pages/profile_page.dart';
import 'pages/service.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage>
    with SingleTickerProviderStateMixin {
  int _navIndex = 0;
  String _location = 'Fetching location...';
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _fetchLocation();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _fetchLocation() async {
    try {
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.deniedForever) {
        setState(() => _location = 'Location denied');
        return;
      }

      final Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      final List<Placemark> placemarks = await placemarkFromCoordinates(
        position.latitude,
        position.longitude,
      );

      if (placemarks.isNotEmpty) {
        final Placemark place = placemarks.first;
        final sub = place.subLocality ?? '';
        final city = place.locality ?? '';
        setState(() {
          _location = sub.isNotEmpty ? '$sub, $city' : city;
        });
      }
    } catch (_) {
      setState(() => _location = 'Location unavailable');
    }
  }

  Widget _buildBody() {
    switch (_navIndex) {
      case 1:
        return const OrdersPage();
      case 2:
        return const ProfilePage();
      default:
        return _HomeContent(tabController: _tabController);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: TopBar(
        location: _location,
        onLocationChanged: (newLocation) {
          setState(() => _location = newLocation);
        },
      ),
      body: _buildBody(),
      bottomNavigationBar: BottomNav(
        currentIndex: _navIndex,
        onTap: (index) => setState(() => _navIndex = index),
      ),
    );
  }
}

// ─────────────────────────────────────────────
// HOME CONTENT
// ─────────────────────────────────────────────
class _HomeContent extends StatelessWidget {
  final TabController tabController;

  const _HomeContent({required this.tabController});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'What do you need?',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.black,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Select a service to get started',
            style: TextStyle(fontSize: 13, color: Colors.black45),
          ),
          const SizedBox(height: 20),

          // ── Two Side-by-Side Banners ──
          Row(
            children: [
              // Instant Service Banner
              Expanded(
                child: _ServiceBanner(
                  icon: Icons.bolt,
                  title: 'Instant\nService',
                  subtitle: 'Ready in\n3 hours',
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            const ServicePage(serviceType: ServiceType.instant),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(width: 12),
              // Schedule Pickup Banner
              Expanded(
                child: _ServiceBanner(
                  icon: Icons.calendar_today,
                  title: 'Schedule\nPickup',
                  subtitle: 'Pick your\ntime slot',
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const ServicePage(
                          serviceType: ServiceType.schedule,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────
// SERVICE BANNER WIDGET
// ─────────────────────────────────────────────
class _ServiceBanner extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _ServiceBanner({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 160,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.black,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            // Icon circle
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: Colors.white, size: 24),
            ),
            // Text
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 11,
                    color: Colors.white60,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
