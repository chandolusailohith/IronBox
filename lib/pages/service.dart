import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

enum ServiceType { instant, schedule }

// ─────────────────────────────────────────────
// CONSTANTS
// ─────────────────────────────────────────────
const double kTaxRate = 0.05;
const double kDeliveryCharge = 30.0;
const double kInstantCharge = 50.0;

// ─────────────────────────────────────────────
// DATA MODELS
// ─────────────────────────────────────────────
enum Gender { men, women }

enum IronType { coal, steam, dry, press }

extension IronTypeInfo on IronType {
  String get label {
    switch (this) {
      case IronType.coal:
        return 'Coal Iron';
      case IronType.steam:
        return 'Steam Iron';
      case IronType.dry:
        return 'Dry Iron';
      case IronType.press:
        return 'Press Iron';
    }
  }

  String get emoji {
    switch (this) {
      case IronType.coal:
        return '🪨';
      case IronType.steam:
        return '💨';
      case IronType.dry:
        return '🔥';
      case IronType.press:
        return '👔';
    }
  }

  String get duration {
    switch (this) {
      case IronType.coal:
        return '6–8 hrs';
      case IronType.steam:
        return '3–4 hrs';
      case IronType.dry:
        return '2–3 hrs';
      case IronType.press:
        return '8–12 hrs';
    }
  }

  String get durationNote {
    switch (this) {
      case IronType.coal:
        return 'Traditional method. Deep crease stays crisp for 6–8 hours.';
      case IronType.steam:
        return 'Moisture removes wrinkles. Crease lasts 3–4 hours.';
      case IronType.dry:
        return 'Quick heat press. Light crease, lasts 2–3 hours.';
      case IronType.press:
        return 'Professional press machine. Sharpest crease, lasts 8–12 hours.';
    }
  }
}

IconData clothIcon(String name) {
  const map = {
    'Shirt': Icons.dry_cleaning,
    'Pants': Icons.checkroom,
    'Dhoti': Icons.straighten,
    'Kurta': Icons.style,
    'T-Shirt': Icons.dry_cleaning,
    'Blazer': Icons.cases,
    'Sherwani': Icons.cases_outlined,
    'Vest / Banyan': Icons.dry_cleaning_outlined,
    'Saree': Icons.straighten,
    'Salwar Suit': Icons.style,
    'Kurti': Icons.dry_cleaning,
    'Blouse': Icons.dry_cleaning_outlined,
    'Lehenga': Icons.cases,
    'Dupatta': Icons.straighten,
    'Gown': Icons.cases_outlined,
    'Churidar': Icons.checkroom,
  };
  return map[name] ?? Icons.checkroom;
}

class ClothItem {
  final String name;
  final double price;
  final IconData icon;
  final Gender gender;

  ClothItem({
    required this.name,
    required this.price,
    required this.icon,
    required this.gender,
  });
}

class CartItem {
  final ClothItem cloth;
  final Gender gender;
  int quantity;
  IronType ironType;
  double ironExtraCharge;

  CartItem({
    required this.cloth,
    required this.gender,
    required this.quantity,
    required this.ironType,
    required this.ironExtraCharge,
  });

  double get totalPrice => (cloth.price + ironExtraCharge) * quantity;
}

// ─────────────────────────────────────────────
// FIRESTORE PRICE SERVICE
// ─────────────────────────────────────────────
class PriceService {
  static final _db = FirebaseFirestore.instance;

  static Future<List<ClothItem>> fetchClothes(Gender gender) async {
    final snapshot = await _db
        .collection('prices')
        .where('gender', isEqualTo: gender.name)
        .get();

    return snapshot.docs.map((doc) {
      return ClothItem(
        name: doc['name'] as String,
        price: (doc['price'] as num).toDouble(),
        icon: clothIcon(doc['name'] as String),
        gender: gender,
      );
    }).toList();
  }

  static Future<Map<IronType, double>> fetchIronPrices() async {
    final snapshot = await _db.collection('iron_prices').get();
    final result = <IronType, double>{};
    for (final doc in snapshot.docs) {
      try {
        final ironType = IronType.values.firstWhere((i) => i.name == doc.id);
        result[ironType] = (doc['extraCharge'] as num).toDouble();
      } catch (_) {}
    }
    return result;
  }
}

// ─────────────────────────────────────────────
// SERVICE PAGE
// ─────────────────────────────────────────────
class ServicePage extends StatefulWidget {
  final ServiceType serviceType;
  const ServicePage({super.key, required this.serviceType});

  @override
  State<ServicePage> createState() => _ServicePageState();
}

class _ServicePageState extends State<ServicePage> {
  int _step = 0;
  Gender? _selectedGender;
  final List<CartItem> _cart = [];
  final Map<ClothItem, int> _tempSelected = {};
  IronType _tempIronType = IronType.steam;

  List<ClothItem> _currentClothes = [];
  Map<IronType, double> _ironPrices = {};
  bool _loadingClothes = false;
  bool _loadingIron = false;
  String? _errorMessage;

  void _selectGender(Gender g) async {
    setState(() {
      _selectedGender = g;
      _tempSelected.clear();
      _loadingClothes = true;
      _errorMessage = null;
      _step = 1;
    });
    try {
      final clothes = await PriceService.fetchClothes(g);
      setState(() {
        _currentClothes = clothes;
        _loadingClothes = false;
      });
    } catch (e) {
      setState(() {
        _loadingClothes = false;
        _errorMessage = 'Failed to load prices. Check your connection.';
      });
    }
  }

  void _addToCart() {
    for (final entry in _tempSelected.entries) {
      if (entry.value > 0) {
        final ironCharge = _ironPrices[_tempIronType] ?? 0;
        final existing = _cart.indexWhere(
          (c) =>
              c.cloth.name == entry.key.name &&
              c.gender == _selectedGender &&
              c.ironType == _tempIronType,
        );
        if (existing >= 0) {
          _cart[existing].quantity += entry.value;
        } else {
          _cart.add(
            CartItem(
              cloth: entry.key,
              gender: _selectedGender!,
              quantity: entry.value,
              ironType: _tempIronType,
              ironExtraCharge: ironCharge,
            ),
          );
        }
      }
    }
  }

  void _onConfirmClothes() async {
    if (_tempSelected.isEmpty || _tempSelected.values.every((v) => v == 0)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select at least one item'),
          backgroundColor: Colors.black,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    setState(() {
      _loadingIron = true;
      _errorMessage = null;
      _step = 2;
    });
    try {
      final ironPrices = await PriceService.fetchIronPrices();
      setState(() {
        _ironPrices = ironPrices;
        _loadingIron = false;
      });
    } catch (e) {
      setState(() {
        _loadingIron = false;
        _errorMessage = 'Failed to load iron prices. Check your connection.';
      });
    }
  }

  void _onConfirmIron() {
    _addToCart();
    setState(() => _step = 3);
  }

  void _addAnotherCategory() {
    setState(() {
      _tempSelected.clear();
      _tempIronType = IronType.steam;
      _currentClothes = [];
      _errorMessage = null;
      _step = 0;
    });
  }

  double get _cartTotal => _cart.fold(0, (sum, item) => sum + item.totalPrice);
  int get _cartCount => _cart.fold(0, (sum, item) => sum + item.quantity);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: _buildAppBar(),
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        transitionBuilder: (child, animation) => SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(1, 0),
            end: Offset.zero,
          ).animate(animation),
          child: child,
        ),
        child: _buildStep(),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      backgroundColor: Colors.white,
      elevation: 1,
      shadowColor: Colors.black12,
      leading: GestureDetector(
        onTap: () {
          if (_step == 0) {
            Navigator.pop(context);
          } else {
            setState(() => _step -= 1);
          }
        },
        child: const Icon(Icons.arrow_back, color: Colors.black),
      ),
      title: Text(
        widget.serviceType == ServiceType.instant
            ? 'Instant Service'
            : 'Schedule Pickup',
        style: const TextStyle(
          color: Colors.black,
          fontWeight: FontWeight.bold,
          fontSize: 16,
        ),
      ),
      actions: [
        if (_cart.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Stack(
              alignment: Alignment.topRight,
              children: [
                const Icon(
                  Icons.shopping_bag_outlined,
                  color: Colors.black,
                  size: 26,
                ),
                if (_cartCount > 0)
                  Positioned(
                    top: 0,
                    right: 0,
                    child: Container(
                      width: 16,
                      height: 16,
                      decoration: const BoxDecoration(
                        color: Colors.black,
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: Text(
                          '$_cartCount',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildStep() {
    if (_errorMessage != null) {
      return _ErrorView(
        key: const ValueKey('error'),
        message: _errorMessage!,
        onRetry: () {
          if (_step == 1) {
            _selectGender(_selectedGender!);
          } else if (_step == 2) {
            _onConfirmClothes();
          }
        },
      );
    }

    switch (_step) {
      case 0:
        return _GenderStep(
          key: const ValueKey('gender'),
          onSelect: _selectGender,
        );
      case 1:
        if (_loadingClothes) {
          return const _LoadingView(
            key: ValueKey('loading_clothes'),
            message: 'Fetching prices from database...',
          );
        }
        if (_currentClothes.isEmpty) {
          return _ErrorView(
            key: const ValueKey('empty_clothes'),
            message: 'No items found in database for this category.',
            onRetry: () => _selectGender(_selectedGender!),
          );
        }
        return _ClothesStep(
          key: ValueKey('clothes_$_selectedGender'),
          gender: _selectedGender!,
          clothes: _currentClothes,
          selected: _tempSelected,
          onChanged: (cloth, qty) => setState(() => _tempSelected[cloth] = qty),
          onNext: _onConfirmClothes,
        );
      case 2:
        if (_loadingIron) {
          return const _LoadingView(
            key: ValueKey('loading_iron'),
            message: 'Fetching iron prices...',
          );
        }
        return _IronTypeStep(
          key: const ValueKey('iron'),
          selectedType: _tempIronType,
          ironPrices: _ironPrices,
          onChanged: (type) => setState(() => _tempIronType = type),
          onConfirm: _onConfirmIron,
        );
      case 3:
        return _SummaryStep(
          key: const ValueKey('summary'),
          cart: _cart,
          serviceType: widget.serviceType,
          cartTotal: _cartTotal,
          onAddMore: _addAnotherCategory,
          // ── WIRED: navigate to order confirmation ──
          onProceed: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => OrderConfirmationPage(
                  cart: _cart,
                  serviceType: widget.serviceType,
                  cartTotal: _cartTotal,
                ),
              ),
            );
          },
        );
      default:
        return const SizedBox.shrink();
    }
  }
}

// ─────────────────────────────────────────────
// LOADING VIEW
// ─────────────────────────────────────────────
class _LoadingView extends StatelessWidget {
  final String message;
  const _LoadingView({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const CircularProgressIndicator(color: Colors.black, strokeWidth: 2),
          const SizedBox(height: 16),
          Text(
            message,
            style: const TextStyle(fontSize: 14, color: Colors.black45),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────
// ERROR VIEW
// ─────────────────────────────────────────────
class _ErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorView({super.key, required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.cloud_off_outlined,
              size: 48,
              color: Colors.black26,
            ),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14, color: Colors.black54),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text('Retry'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.black,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
// STEP 0: GENDER SELECTION
// ─────────────────────────────────────────────
class _GenderStep extends StatelessWidget {
  final ValueChanged<Gender> onSelect;
  const _GenderStep({super.key, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _StepIndicator(current: 1, total: 3),
          const SizedBox(height: 24),
          const Text(
            'Who are we ironing for?',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: Colors.black,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Select a category to browse clothes',
            style: TextStyle(fontSize: 14, color: Colors.black45),
          ),
          const SizedBox(height: 32),
          _GenderCard(
            emoji: '👔',
            label: 'Men',
            subtitle: 'Shirts, Pants, Dhoti, Kurta & more',
            onTap: () => onSelect(Gender.men),
          ),
          const SizedBox(height: 16),
          _GenderCard(
            emoji: '👗',
            label: 'Women',
            subtitle: 'Saree, Kurti, Lehenga, Salwar & more',
            onTap: () => onSelect(Gender.women),
          ),
        ],
      ),
    );
  }
}

class _GenderCard extends StatelessWidget {
  final String emoji;
  final String label;
  final String subtitle;
  final VoidCallback onTap;

  const _GenderCard({
    required this.emoji,
    required this.label,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: Colors.black12),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Text(emoji, style: const TextStyle(fontSize: 36)),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.black,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: const TextStyle(fontSize: 13, color: Colors.black45),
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

// ─────────────────────────────────────────────
// STEP 1: CLOTHES SELECTION
// ─────────────────────────────────────────────
class _ClothesStep extends StatelessWidget {
  final Gender gender;
  final List<ClothItem> clothes;
  final Map<ClothItem, int> selected;
  final void Function(ClothItem, int) onChanged;
  final VoidCallback onNext;

  const _ClothesStep({
    super.key,
    required this.gender,
    required this.clothes,
    required this.selected,
    required this.onChanged,
    required this.onNext,
  });

  int get totalItems => selected.values.fold(0, (sum, v) => sum + v);

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _StepIndicator(current: 2, total: 3),
                const SizedBox(height: 24),
                Text(
                  gender == Gender.men ? 'Men\'s Clothes' : 'Women\'s Clothes',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: Colors.black,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Add items and set quantity for each',
                  style: TextStyle(fontSize: 14, color: Colors.black45),
                ),
                const SizedBox(height: 20),
                ...clothes.map((cloth) {
                  final qty = selected[cloth] ?? 0;
                  return _ClothTile(
                    cloth: cloth,
                    quantity: qty,
                    onAdd: () => onChanged(cloth, qty + 1),
                    onRemove: () {
                      if (qty > 0) onChanged(cloth, qty - 1);
                    },
                  );
                }),
              ],
            ),
          ),
        ),
        _BottomBar(
          label: totalItems > 0
              ? 'Continue with $totalItems item${totalItems > 1 ? 's' : ''}'
              : 'Select at least one item',
          enabled: totalItems > 0,
          onTap: onNext,
        ),
      ],
    );
  }
}

class _ClothTile extends StatelessWidget {
  final ClothItem cloth;
  final int quantity;
  final VoidCallback onAdd;
  final VoidCallback onRemove;

  const _ClothTile({
    required this.cloth,
    required this.quantity,
    required this.onAdd,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final isSelected = quantity > 0;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: isSelected ? Colors.black : Colors.white,
        border: Border.all(color: isSelected ? Colors.black : Colors.black12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(
            cloth.icon,
            color: isSelected ? Colors.white : Colors.black54,
            size: 22,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  cloth.name,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                    color: isSelected ? Colors.white : Colors.black,
                  ),
                ),
                Text(
                  '₹${cloth.price.toStringAsFixed(0)}/piece',
                  style: TextStyle(
                    fontSize: 12,
                    color: isSelected ? Colors.white60 : Colors.black38,
                  ),
                ),
              ],
            ),
          ),
          Row(
            children: [
              _QtyButton(
                icon: Icons.remove,
                isSelected: isSelected,
                onTap: onRemove,
              ),
              SizedBox(
                width: 32,
                child: Center(
                  child: Text(
                    '$quantity',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      color: isSelected ? Colors.white : Colors.black,
                    ),
                  ),
                ),
              ),
              _QtyButton(icon: Icons.add, isSelected: isSelected, onTap: onAdd),
            ],
          ),
        ],
      ),
    );
  }
}

class _QtyButton extends StatelessWidget {
  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;

  const _QtyButton({
    required this.icon,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: isSelected
              ? Colors.white.withOpacity(0.2)
              : Colors.black.withOpacity(0.06),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(
          icon,
          size: 16,
          color: isSelected ? Colors.white : Colors.black45,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
// STEP 2: IRON TYPE SELECTION
// ─────────────────────────────────────────────
class _IronTypeStep extends StatelessWidget {
  final IronType selectedType;
  final Map<IronType, double> ironPrices;
  final ValueChanged<IronType> onChanged;
  final VoidCallback onConfirm;

  const _IronTypeStep({
    super.key,
    required this.selectedType,
    required this.ironPrices,
    required this.onChanged,
    required this.onConfirm,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _StepIndicator(current: 3, total: 3),
                const SizedBox(height: 24),
                const Text(
                  'Choose Iron Type',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: Colors.black,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Different irons give different crease durations',
                  style: TextStyle(fontSize: 14, color: Colors.black45),
                ),
                const SizedBox(height: 20),
                ...IronType.values.map((type) {
                  final isSelected = selectedType == type;
                  final extraCharge = ironPrices[type] ?? 0;
                  return GestureDetector(
                    onTap: () => onChanged(type),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: isSelected ? Colors.black : Colors.white,
                        border: Border.all(
                          color: isSelected ? Colors.black : Colors.black12,
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Column(
                            children: [
                              Text(
                                type.emoji,
                                style: const TextStyle(fontSize: 28),
                              ),
                              const SizedBox(height: 4),
                              if (isSelected)
                                const Icon(
                                  Icons.check_circle,
                                  color: Colors.white,
                                  size: 16,
                                ),
                            ],
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      type.label,
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.bold,
                                        color: isSelected
                                            ? Colors.white
                                            : Colors.black,
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isSelected
                                            ? Colors.white.withOpacity(0.2)
                                            : Colors.black.withOpacity(0.06),
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: Text(
                                        extraCharge == 0
                                            ? 'No extra charge'
                                            : '+₹${extraCharge.toStringAsFixed(0)}/piece',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: isSelected
                                              ? Colors.white
                                              : Colors.black54,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  type.durationNote,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: isSelected
                                        ? Colors.white70
                                        : Colors.black45,
                                    height: 1.4,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Icon(
                                      Icons.timer_outlined,
                                      size: 14,
                                      color: isSelected
                                          ? Colors.white60
                                          : Colors.black38,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      'Crease stays: ${type.duration}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: isSelected
                                            ? Colors.white70
                                            : Colors.black54,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
        _BottomBar(
          label: 'Add to Cart',
          enabled: true,
          onTap: onConfirm,
          icon: Icons.shopping_bag_outlined,
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────
// STEP 3: CART SUMMARY
// ─────────────────────────────────────────────
class _SummaryStep extends StatelessWidget {
  final List<CartItem> cart;
  final ServiceType serviceType;
  final double cartTotal;
  final VoidCallback onAddMore;
  final VoidCallback onProceed;

  const _SummaryStep({
    super.key,
    required this.cart,
    required this.serviceType,
    required this.cartTotal,
    required this.onAddMore,
    required this.onProceed,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Your Cart 🛍️',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: Colors.black,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${cart.fold(0, (s, i) => s + i.quantity)} items added',
                  style: const TextStyle(fontSize: 14, color: Colors.black45),
                ),
                const SizedBox(height: 20),
                if (cart.any((c) => c.gender == Gender.men)) ...[
                  const _SectionHeader(label: '👔 Men\'s'),
                  const SizedBox(height: 8),
                  ...cart
                      .where((c) => c.gender == Gender.men)
                      .map((item) => _CartTile(item: item)),
                  const SizedBox(height: 16),
                ],
                if (cart.any((c) => c.gender == Gender.women)) ...[
                  const _SectionHeader(label: '👗 Women\'s'),
                  const SizedBox(height: 8),
                  ...cart
                      .where((c) => c.gender == Gender.women)
                      .map((item) => _CartTile(item: item)),
                  const SizedBox(height: 16),
                ],
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.03),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.black12),
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Subtotal',
                            style: TextStyle(
                              fontSize: 14,
                              color: Colors.black54,
                            ),
                          ),
                          Text(
                            '₹${cartTotal.toStringAsFixed(0)}',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: Colors.black,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Divider(height: 1, color: Colors.black12),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Total',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Colors.black,
                            ),
                          ),
                          Text(
                            '₹${cartTotal.toStringAsFixed(0)}',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Colors.black,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                GestureDetector(
                  onTap: onAddMore,
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.black),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.add, color: Colors.black, size: 18),
                        SizedBox(width: 8),
                        Text(
                          'Add Another Category',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: Colors.black,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 80),
              ],
            ),
          ),
        ),
        _BottomBar(
          label: 'Proceed to Confirm  ·  ₹${cartTotal.toStringAsFixed(0)}',
          enabled: true,
          onTap: onProceed,
          icon: Icons.arrow_forward,
        ),
      ],
    );
  }
}

class _CartTile extends StatelessWidget {
  final CartItem item;
  const _CartTile({required this.item});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: Colors.black12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(item.cloth.icon, color: Colors.black54, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.cloth.name,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                    color: Colors.black,
                  ),
                ),
                Text(
                  '${item.ironType.label}  ·  ${item.ironType.duration}',
                  style: const TextStyle(fontSize: 11, color: Colors.black38),
                ),
              ],
            ),
          ),
          Text(
            '×${item.quantity}',
            style: const TextStyle(
              fontSize: 13,
              color: Colors.black54,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(width: 12),
          Text(
            '₹${item.totalPrice.toStringAsFixed(0)}',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: Colors.black,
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
class _StepIndicator extends StatelessWidget {
  final int current;
  final int total;

  const _StepIndicator({super.key, required this.current, required this.total});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: List.generate(total, (i) {
        final active = i < current;
        return Expanded(
          child: Container(
            margin: EdgeInsets.only(right: i < total - 1 ? 6 : 0),
            height: 4,
            decoration: BoxDecoration(
              color: active ? Colors.black : Colors.black12,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        );
      }),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String label;
  const _SectionHeader({super.key, required this.label});

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: const TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.bold,
        color: Colors.black87,
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  final String label;
  final bool enabled;
  final VoidCallback onTap;
  final IconData? icon;

  const _BottomBar({
    required this.label,
    required this.enabled,
    required this.onTap,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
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
      child: SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          onPressed: enabled ? onTap : null,
          icon: Icon(icon ?? Icons.arrow_forward, size: 18),
          label: Text(label),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
            disabledBackgroundColor: Colors.black12,
            disabledForegroundColor: Colors.black38,
            padding: const EdgeInsets.symmetric(vertical: 14),
            textStyle: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.3,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
      ),
    );
  }
}

// ═════════════════════════════════════════════
// ORDER CONFIRMATION PAGE
// ═════════════════════════════════════════════
class OrderConfirmationPage extends StatefulWidget {
  final List<CartItem> cart;
  final ServiceType serviceType;
  final double cartTotal;

  const OrderConfirmationPage({
    super.key,
    required this.cart,
    required this.serviceType,
    required this.cartTotal,
  });

  @override
  State<OrderConfirmationPage> createState() => _OrderConfirmationPageState();
}

class _OrderConfirmationPageState extends State<OrderConfirmationPage> {
  final _formKey = GlobalKey<FormState>();
  final _addressCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();

  bool _placing = false;
  bool _orderPlaced = false;
  String? _orderId;

  double get _subtotal => widget.cartTotal;
  double get _instantFee =>
      widget.serviceType == ServiceType.instant ? kInstantCharge : 0;
  double get _taxable => _subtotal + _instantFee;
  double get _tax => double.parse((_taxable * kTaxRate).toStringAsFixed(2));
  double get _delivery => kDeliveryCharge;
  double get _grandTotal => _taxable + _tax + _delivery;

  Future<void> _placeOrder() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _placing = true);

    try {
      final uid = FirebaseAuth.instance.currentUser?.uid ?? 'guest';
      final ref = FirebaseFirestore.instance.collection('orders').doc();

      final itemsList = widget.cart
          .map(
            (item) => {
              'name': item.cloth.name,
              'gender': item.gender.name,
              'ironType': item.ironType.name,
              'ironLabel': item.ironType.label,
              'quantity': item.quantity,
              'pricePerPiece': item.cloth.price,
              'ironExtraCharge': item.ironExtraCharge,
              'itemTotal': item.totalPrice,
            },
          )
          .toList();

      await ref.set({
        'orderId': ref.id,
        'userId': uid,
        'createdAt': Timestamp.fromDate(DateTime.now()),
        'status': 'pending',
        'serviceType': widget.serviceType.name,
        'isInstant': widget.serviceType == ServiceType.instant,
        'address': _addressCtrl.text.trim(),
        'phone': _phoneCtrl.text.trim(),
        'note': _noteCtrl.text.trim(),
        'items': itemsList,
        'totalItems': widget.cart.fold(0, (s, i) => s + i.quantity),
        'subtotal': _subtotal,
        'instantFee': _instantFee,
        'tax': _tax,
        'deliveryCharge': _delivery,
        'grandTotal': _grandTotal,
      });

      setState(() {
        _placing = false;
        _orderPlaced = true;
        _orderId = ref.id;
      });
    } catch (e) {
      setState(() => _placing = false);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('❌ Failed: $e'),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  void dispose() {
    _addressCtrl.dispose();
    _phoneCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_orderPlaced) {
      return _OrderSuccessScreen(orderId: _orderId!);
    }

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 1,
        shadowColor: Colors.black12,
        leading: GestureDetector(
          onTap: () => Navigator.pop(context),
          child: const Icon(Icons.arrow_back, color: Colors.black),
        ),
        title: const Text(
          'Confirm Order',
          style: TextStyle(
            color: Colors.black,
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
      ),
      body: Form(
        key: _formKey,
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _ServiceBadge(serviceType: widget.serviceType),
                    const SizedBox(height: 24),

                    // ── Order items ──
                    const _ConfirmSectionTitle(title: '🧺 Order Items'),
                    const SizedBox(height: 12),
                    ...widget.cart.map((item) => _OrderItemTile(item: item)),
                    const SizedBox(height: 24),

                    // ── Price breakdown ──
                    const _ConfirmSectionTitle(title: '💰 Price Breakdown'),
                    const SizedBox(height: 12),
                    _PriceBreakdown(
                      subtotal: _subtotal,
                      instantFee: _instantFee,
                      tax: _tax,
                      delivery: _delivery,
                      grandTotal: _grandTotal,
                      isInstant: widget.serviceType == ServiceType.instant,
                    ),
                    const SizedBox(height: 24),

                    // ── Delivery details ──
                    const _ConfirmSectionTitle(title: '📍 Delivery Details'),
                    const SizedBox(height: 12),

                    _InputField(
                      controller: _addressCtrl,
                      label: 'Pickup / Delivery Address',
                      hint: 'Enter your full address',
                      icon: Icons.location_on_outlined,
                      maxLines: 3,
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) {
                          return 'Please enter your address';
                        }
                        if (v.trim().length < 10) {
                          return 'Please enter a complete address';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 14),

                    _InputField(
                      controller: _phoneCtrl,
                      label: 'Mobile Number',
                      hint: '10-digit mobile number',
                      icon: Icons.phone_outlined,
                      keyboardType: TextInputType.phone,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(10),
                      ],
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) {
                          return 'Please enter your mobile number';
                        }
                        if (v.trim().length != 10) {
                          return 'Enter a valid 10-digit number';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 14),

                    _InputField(
                      controller: _noteCtrl,
                      label: 'Special Instructions (Optional)',
                      hint: 'E.g. handle saree carefully',
                      icon: Icons.note_outlined,
                      maxLines: 2,
                    ),
                    const SizedBox(height: 100),
                  ],
                ),
              ),
            ),

            // ── Place order bar ──
            _PlaceOrderBar(
              grandTotal: _grandTotal,
              placing: _placing,
              onTap: _placeOrder,
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
// ORDER SUCCESS SCREEN
// ─────────────────────────────────────────────
class _OrderSuccessScreen extends StatelessWidget {
  final String orderId;
  const _OrderSuccessScreen({required this.orderId});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 90,
                height: 90,
                decoration: const BoxDecoration(
                  color: Colors.black,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.check, color: Colors.white, size: 48),
              ),
              const SizedBox(height: 24),
              const Text(
                'Order Placed! 🎉',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                  color: Colors.black,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Your clothes will be picked up shortly.\nWe\'ll keep you updated.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: Colors.black45),
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.05),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.receipt_outlined,
                      size: 16,
                      color: Colors.black54,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Order ID: ${orderId.substring(0, 8).toUpperCase()}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.black54,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 40),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () =>
                      Navigator.of(context).popUntil((route) => route.isFirst),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.black,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'Back to Home',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
// CONFIRMATION PAGE WIDGETS
// ─────────────────────────────────────────────
class _ServiceBadge extends StatelessWidget {
  final ServiceType serviceType;
  const _ServiceBadge({required this.serviceType});

  @override
  Widget build(BuildContext context) {
    final isInstant = serviceType == ServiceType.instant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.black,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isInstant ? Icons.flash_on : Icons.calendar_today_outlined,
            color: Colors.white,
            size: 16,
          ),
          const SizedBox(width: 8),
          Text(
            isInstant ? 'Instant Pickup' : 'Scheduled Pickup',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}

class _ConfirmSectionTitle extends StatelessWidget {
  final String title;
  const _ConfirmSectionTitle({required this.title});

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.bold,
        color: Colors.black,
      ),
    );
  }
}

class _OrderItemTile extends StatelessWidget {
  final CartItem item;
  const _OrderItemTile({required this.item});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.03),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.black12),
      ),
      child: Row(
        children: [
          Icon(item.cloth.icon, size: 20, color: Colors.black54),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.cloth.name,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                    color: Colors.black,
                  ),
                ),
                Text(
                  '${item.gender.name[0].toUpperCase()}${item.gender.name.substring(1)}  ·  ${item.ironType.label}  ·  ${item.ironType.duration}',
                  style: const TextStyle(fontSize: 11, color: Colors.black38),
                ),
              ],
            ),
          ),
          Text(
            '×${item.quantity}',
            style: const TextStyle(
              fontSize: 13,
              color: Colors.black54,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(width: 10),
          Text(
            '₹${item.totalPrice.toStringAsFixed(0)}',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: Colors.black,
            ),
          ),
        ],
      ),
    );
  }
}

class _PriceBreakdown extends StatelessWidget {
  final double subtotal;
  final double instantFee;
  final double tax;
  final double delivery;
  final double grandTotal;
  final bool isInstant;

  const _PriceBreakdown({
    required this.subtotal,
    required this.instantFee,
    required this.tax,
    required this.delivery,
    required this.grandTotal,
    required this.isInstant,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.03),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.black12),
      ),
      child: Column(
        children: [
          _PriceRow(label: 'Subtotal', value: subtotal),
          if (isInstant) ...[
            const SizedBox(height: 8),
            _PriceRow(
              label: '⚡ Instant Pickup Fee',
              value: instantFee,
              sublabel: 'Priority service charge',
            ),
          ],
          const SizedBox(height: 8),
          _PriceRow(
            label: 'GST (5%)',
            value: tax,
            sublabel: 'On ironing + service charges',
          ),
          const SizedBox(height: 8),
          _PriceRow(
            label: '🚚 Delivery Charge',
            value: delivery,
            sublabel: 'Pickup & drop',
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: Colors.black12),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Grand Total',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.black,
                ),
              ),
              Text(
                '₹${grandTotal.toStringAsFixed(0)}',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Colors.black,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PriceRow extends StatelessWidget {
  final String label;
  final double value;
  final String? sublabel;

  const _PriceRow({required this.label, required this.value, this.sublabel});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(fontSize: 13, color: Colors.black87),
              ),
              if (sublabel != null)
                Text(
                  sublabel!,
                  style: const TextStyle(fontSize: 11, color: Colors.black38),
                ),
            ],
          ),
        ),
        Text(
          '₹${value.toStringAsFixed(0)}',
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Colors.black,
          ),
        ),
      ],
    );
  }
}

class _InputField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String hint;
  final IconData icon;
  final int maxLines;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final String? Function(String?)? validator;

  const _InputField({
    required this.controller,
    required this.label,
    required this.hint,
    required this.icon,
    this.maxLines = 1,
    this.keyboardType,
    this.inputFormatters,
    this.validator,
  });

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      maxLines: maxLines,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      validator: validator,
      style: const TextStyle(fontSize: 14, color: Colors.black),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon, color: Colors.black38, size: 20),
        labelStyle: const TextStyle(color: Colors.black45, fontSize: 13),
        hintStyle: const TextStyle(color: Colors.black26, fontSize: 13),
        filled: true,
        fillColor: Colors.black.withOpacity(0.03),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        enabledBorder: OutlineInputBorder(
          borderSide: const BorderSide(color: Colors.black12),
          borderRadius: BorderRadius.circular(12),
        ),
        focusedBorder: OutlineInputBorder(
          borderSide: const BorderSide(color: Colors.black, width: 1.5),
          borderRadius: BorderRadius.circular(12),
        ),
        errorBorder: OutlineInputBorder(
          borderSide: const BorderSide(color: Colors.red),
          borderRadius: BorderRadius.circular(12),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderSide: const BorderSide(color: Colors.red, width: 1.5),
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );
  }
}

class _PlaceOrderBar extends StatelessWidget {
  final double grandTotal;
  final bool placing;
  final VoidCallback onTap;

  const _PlaceOrderBar({
    required this.grandTotal,
    required this.placing,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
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
      child: SizedBox(
        width: double.infinity,
        child: ElevatedButton(
          onPressed: placing ? null : onTap,
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
            disabledBackgroundColor: Colors.black12,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: placing
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2,
                  ),
                )
              : Text(
                  'Place Order  ·  ₹${grandTotal.toStringAsFixed(0)}',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
        ),
      ),
    );
  }
}
