import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'package:http/http.dart' as http;

class LocationPickerSheet extends StatefulWidget {
  // ── NEW: optional param to skip selection screen ──
  final bool initialUseCurrentLocation;

  const LocationPickerSheet({
    super.key,
    this.initialUseCurrentLocation = false,
  });

  @override
  State<LocationPickerSheet> createState() => _LocationPickerSheetState();
}

class _LocationPickerSheetState extends State<LocationPickerSheet> {
  late int _step;

  @override
  void initState() {
    super.initState();
    // 0 = selection screen, 1 = GPS map, 2 = search map
    // If initialUseCurrentLocation=true → skip to GPS map (step 1)
    _step = widget.initialUseCurrentLocation ? 1 : 0;
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      child: _step == 0
          ? _SelectionSheet(
              key: const ValueKey('selection'),
              onCurrentLocation: () => setState(() => _step = 1),
              onDifferentLocation: () => setState(() => _step = 2),
            )
          : _MapPickerSheet(
              key: ValueKey(_step),
              useCurrentLocation: _step == 1,
              onConfirm: (address) => Navigator.pop(context, address),
              onBack: () => setState(() => _step = 0),
            ),
    );
  }
}

// ─────────────────────────────────────────────
// STEP 0: Selection Sheet
// ─────────────────────────────────────────────
class _SelectionSheet extends StatelessWidget {
  final VoidCallback onCurrentLocation;
  final VoidCallback onDifferentLocation;

  const _SelectionSheet({
    super.key,
    required this.onCurrentLocation,
    required this.onDifferentLocation,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _handle(),
          const SizedBox(height: 20),
          const Text(
            'Choose Location',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.black,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'How would you like to set your delivery location?',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: Colors.black45),
          ),
          const SizedBox(height: 24),
          _LocationOptionTile(
            icon: Icons.my_location,
            title: 'Use Current Location',
            subtitle: 'Automatically detect via GPS',
            onTap: onCurrentLocation,
          ),
          const SizedBox(height: 12),
          _LocationOptionTile(
            icon: Icons.search,
            title: 'Use Different Location',
            subtitle: 'Search and pin any location',
            onTap: onDifferentLocation,
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────
// STEP 1 & 2: OSM Map Picker
// ─────────────────────────────────────────────
class _MapPickerSheet extends StatefulWidget {
  final bool useCurrentLocation;
  final ValueChanged<String> onConfirm;
  final VoidCallback onBack;

  const _MapPickerSheet({
    super.key,
    required this.useCurrentLocation,
    required this.onConfirm,
    required this.onBack,
  });

  @override
  State<_MapPickerSheet> createState() => _MapPickerSheetState();
}

class _MapPickerSheetState extends State<_MapPickerSheet> {
  final MapController _mapController = MapController();
  LatLng _pinLocation = const LatLng(17.3850, 78.4867); // Default: Hyderabad
  String _address = 'Move the map to select location';
  bool _loading = true;
  bool _mapReady = false;

  final TextEditingController _searchController = TextEditingController();
  List<dynamic> _suggestions = [];
  bool _showSuggestions = false;
  bool _searchLoading = false;

  @override
  void initState() {
    super.initState();
    if (widget.useCurrentLocation) {
      _fetchGPSLocation();
    } else {
      setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _fetchGPSLocation() async {
    try {
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.deniedForever) {
        setState(() {
          _address = 'Location permission denied';
          _loading = false;
        });
        return;
      }

      final Position pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );
      final LatLng latLng = LatLng(pos.latitude, pos.longitude);
      setState(() => _pinLocation = latLng);

      if (_mapReady) {
        _mapController.move(latLng, 16);
      }
      await _reverseGeocode(latLng);
    } catch (_) {
      setState(() {
        _address = 'Could not fetch location';
        _loading = false;
      });
    }
  }

  Future<void> _reverseGeocode(LatLng latLng) async {
    setState(() => _loading = true);
    try {
      final url = Uri.parse(
        'https://nominatim.openstreetmap.org/reverse'
        '?lat=${latLng.latitude}&lon=${latLng.longitude}'
        '&format=json',
      );
      final response = await http.get(
        url,
        headers: {'Accept-Language': 'en', 'User-Agent': 'CadoApp/1.0'},
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final addr = data['address'];
        final parts = [
          addr['road'] ?? addr['neighbourhood'] ?? '',
          addr['suburb'] ?? addr['city_district'] ?? '',
          addr['city'] ?? addr['town'] ?? addr['village'] ?? '',
        ].where((s) => s.isNotEmpty).toList();

        setState(() {
          _address = parts.join(', ');
          _loading = false;
        });
      }
    } catch (_) {
      setState(() {
        _address = 'Unknown location';
        _loading = false;
      });
    }
  }

  Future<void> _onSearchChanged(String query) async {
    if (query.length < 3) {
      setState(() {
        _suggestions = [];
        _showSuggestions = false;
      });
      return;
    }

    setState(() => _searchLoading = true);

    try {
      final url = Uri.parse(
        'https://nominatim.openstreetmap.org/search'
        '?q=${Uri.encodeComponent(query)}'
        '&format=json'
        '&addressdetails=1'
        '&limit=6',
      );
      final response = await http.get(
        url,
        headers: {'Accept-Language': 'en', 'User-Agent': 'CadoApp/1.0'},
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as List;
        setState(() {
          _suggestions = data;
          _showSuggestions = data.isNotEmpty;
          _searchLoading = false;
        });
      }
    } catch (_) {
      setState(() => _searchLoading = false);
    }
  }

  void _selectSuggestion(dynamic place) {
    final lat = double.parse(place['lat']);
    final lon = double.parse(place['lon']);
    final latLng = LatLng(lat, lon);
    final parts = (place['display_name'] as String).split(',');
    final shortAddress = parts.take(3).map((s) => s.trim()).join(', ');

    _searchController.text = parts.first.trim();

    setState(() {
      _pinLocation = latLng;
      _address = shortAddress;
      _showSuggestions = false;
      _suggestions = [];
    });

    _mapController.move(latLng, 16);
    FocusScope.of(context).unfocus();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.92,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          // ── Header ──
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Column(
              children: [
                _handle(),
                const SizedBox(height: 14),
                Row(
                  children: [
                    GestureDetector(
                      onTap: widget.onBack,
                      child: const Icon(Icons.arrow_back, color: Colors.black),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      widget.useCurrentLocation
                          ? 'Confirm Your Location'
                          : 'Search Location',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.black,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // ── Search Bar (search mode only) ──
          if (!widget.useCurrentLocation)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: TextField(
                controller: _searchController,
                autofocus: true,
                onChanged: _onSearchChanged,
                decoration: InputDecoration(
                  hintText: 'Search area, street, city...',
                  hintStyle: const TextStyle(
                    color: Colors.black38,
                    fontSize: 13,
                  ),
                  prefixIcon: const Icon(
                    Icons.search,
                    color: Colors.black54,
                    size: 20,
                  ),
                  suffixIcon: _searchLoading
                      ? const Padding(
                          padding: EdgeInsets.all(12),
                          child: SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.black,
                            ),
                          ),
                        )
                      : _searchController.text.isNotEmpty
                      ? GestureDetector(
                          onTap: () {
                            _searchController.clear();
                            setState(() {
                              _suggestions = [];
                              _showSuggestions = false;
                            });
                          },
                          child: const Icon(
                            Icons.close,
                            color: Colors.black38,
                            size: 18,
                          ),
                        )
                      : null,
                  filled: true,
                  fillColor: Colors.grey[100],
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),

          // ── Suggestions Dropdown ──
          if (_showSuggestions)
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              constraints: const BoxConstraints(maxHeight: 220),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: Colors.black12),
                borderRadius: BorderRadius.circular(10),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.06),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: _suggestions.length,
                separatorBuilder: (_, __) =>
                    const Divider(height: 1, color: Colors.black12),
                itemBuilder: (context, index) {
                  final place = _suggestions[index];
                  final parts = (place['display_name'] as String).split(',');
                  final title = parts.first.trim();
                  final subtitle = parts
                      .skip(1)
                      .take(2)
                      .map((s) => s.trim())
                      .join(', ');
                  return ListTile(
                    dense: true,
                    leading: const Icon(
                      Icons.location_on_outlined,
                      color: Colors.black54,
                      size: 18,
                    ),
                    title: Text(
                      title,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.black,
                      ),
                    ),
                    subtitle: Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 11,
                        color: Colors.black45,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: () => _selectSuggestion(place),
                  );
                },
              ),
            ),

          const SizedBox(height: 6),

          // ── OSM Map ──
          Expanded(
            child: Stack(
              children: [
                FlutterMap(
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter: _pinLocation,
                    initialZoom: 15,
                    onMapReady: () {
                      setState(() => _mapReady = true);
                      if (widget.useCurrentLocation) {
                        _mapController.move(_pinLocation, 16);
                      }
                    },
                    onPositionChanged: (position, hasGesture) {
                      if (hasGesture) {
                        setState(() => _pinLocation = position.center);
                      }
                    },
                    onMapEvent: (event) {
                      if (event is MapEventMoveEnd) {
                        _reverseGeocode(_pinLocation);
                      }
                    },
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.cado.app',
                    ),
                  ],
                ),

                // ── Centre pin ──
                const Center(
                  child: Padding(
                    padding: EdgeInsets.only(bottom: 44),
                    child: Icon(
                      Icons.location_pin,
                      size: 48,
                      color: Colors.black,
                    ),
                  ),
                ),

                // ── Loading pill ──
                if (_loading)
                  Positioned(
                    top: 12,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.08),
                              blurRadius: 6,
                            ),
                          ],
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.black,
                              ),
                            ),
                            SizedBox(width: 8),
                            Text(
                              'Fetching address...',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.black54,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                // ── GPS re-centre ──
                Positioned(
                  right: 12,
                  bottom: 12,
                  child: GestureDetector(
                    onTap: _fetchGPSLocation,
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.12),
                            blurRadius: 6,
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.my_location,
                        color: Colors.black,
                        size: 22,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // ── Address + Confirm ──
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            decoration: const BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.black12,
                  blurRadius: 8,
                  offset: Offset(0, -2),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.location_on,
                      color: Colors.black,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _address,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: Colors.black87,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                const Text(
                  'Move the map to adjust your exact location',
                  style: TextStyle(fontSize: 11, color: Colors.black38),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _loading
                        ? null
                        : () => widget.onConfirm(_address),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.black,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: Colors.black26,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: const Text(
                      'Confirm Location',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────
// SHARED WIDGETS
// ─────────────────────────────────────────────
class _LocationOptionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _LocationOptionTile({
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
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          border: Border.all(color: Colors.black12),
          borderRadius: BorderRadius.circular(12),
          color: Colors.white,
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.black,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, color: Colors.white, size: 20),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                      color: Colors.black,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(fontSize: 12, color: Colors.black45),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: Colors.black26),
          ],
        ),
      ),
    );
  }
}

Widget _handle() => Container(
  width: 40,
  height: 4,
  decoration: BoxDecoration(
    color: Colors.black12,
    borderRadius: BorderRadius.circular(2),
  ),
);
