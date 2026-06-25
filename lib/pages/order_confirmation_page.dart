import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'service.dart';
import '../screens/location_picker_screen.dart';

// ─────────────────────────────────────────────
// CONSTANTS
// ─────────────────────────────────────────────
const double kTaxRate = 0.05;
const double kDeliveryCharge = 30.0;
const double kInstantCharge = 50.0;

// ─────────────────────────────────────────────
// SHAKE CONTROLLER
// ─────────────────────────────────────────────
class _ShakeController extends ChangeNotifier {
  void shake() => notifyListeners();
}

class _ShakeWidget extends StatefulWidget {
  final Widget child;
  final _ShakeController controller;
  const _ShakeWidget({required this.child, required this.controller});

  @override
  State<_ShakeWidget> createState() => _ShakeWidgetState();
}

class _ShakeWidgetState extends State<_ShakeWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim;
  late final Animation<double> _offset;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _offset = Tween<double>(
      begin: 0,
      end: 1,
    ).animate(CurvedAnimation(parent: _anim, curve: _ShakeCurve()));
    widget.controller.addListener(_onShake);
  }

  void _onShake() => _anim.forward(from: 0);

  @override
  void dispose() {
    widget.controller.removeListener(_onShake);
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _offset,
      builder: (_, child) => Transform.translate(
        offset: Offset(_offset.value * 10, 0),
        child: child,
      ),
      child: widget.child,
    );
  }
}

class _ShakeCurve extends Curve {
  @override
  double transform(double t) => math.sin(t * math.pi * 5) * (1 - t);
}

// ─────────────────────────────────────────────
// ORDER CONFIRMATION PAGE
// ─────────────────────────────────────────────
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
  final _addressCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  final _addressShake = _ShakeController();
  final _phoneShake = _ShakeController();

  bool _placing = false;
  bool _orderPlaced = false;
  String? _orderId;
  int _locationMode = 0; // 0=none, 1=current GPS, 2=map
  bool _locationLoading = false;
  String? _locationError;
  String? _phoneError;

  // ── Price ──────────────────────────────────
  double get _subtotal => widget.cartTotal;
  double get _instantFee =>
      widget.serviceType == ServiceType.instant ? kInstantCharge : 0;
  double get _taxable => _subtotal + _instantFee;
  double get _tax => double.parse((_taxable * kTaxRate).toStringAsFixed(2));
  double get _delivery => kDeliveryCharge;
  double get _grandTotal => _taxable + _tax + _delivery;

  // ── Validate ───────────────────────────────
  bool _validate() {
    bool valid = true;
    setState(() {
      _locationError = null;
      _phoneError = null;
    });

    if (_addressCtrl.text.trim().length < 10) {
      _addressShake.shake();
      setState(() => _locationError = 'Please pick or enter a valid address');
      valid = false;
    }

    if (_phoneCtrl.text.trim().length != 10) {
      _phoneShake.shake();
      setState(() => _phoneError = 'Enter a valid 10-digit mobile number');
      valid = false;
    }

    return valid;
  }

  // ── Place Order ────────────────────────────
  Future<void> _placeOrder() async {
    if (!_validate()) return;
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
          content: Text('Order failed: $e'),
          backgroundColor: Colors.red.shade700,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
    }
  }

  // ── Location: open sheet ───────────────────
  Future<void> _openLocationSheet({required bool useCurrentLocation}) async {
    setState(() {
      _locationMode = useCurrentLocation ? 1 : 2;
      _locationLoading = true;
      _locationError = null;
    });

    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) =>
          LocationPickerSheet(initialUseCurrentLocation: useCurrentLocation),
    );

    setState(() => _locationLoading = false);

    if (result != null && result.isNotEmpty) {
      setState(() {
        _addressCtrl.text = result;
        _locationError = null;
      });
    } else {
      if (_addressCtrl.text.trim().isEmpty) {
        setState(() => _locationMode = 0);
      }
    }
  }

  @override
  void dispose() {
    _addressCtrl.dispose();
    _phoneCtrl.dispose();
    _noteCtrl.dispose();
    _addressShake.dispose();
    _phoneShake.dispose();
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
        elevation: 0,
        surfaceTintColor: Colors.transparent,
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
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(color: Colors.black12, height: 1),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Service pill ──
                  _buildServicePill(),
                  const SizedBox(height: 28),

                  // ── Order Items ──
                  _buildSectionLabel('Order Items'),
                  const SizedBox(height: 12),
                  ...widget.cart.map((i) => _OrderItemTile(item: i)),
                  const SizedBox(height: 28),

                  // ── Price Breakdown ──
                  _buildSectionLabel('Price Breakdown'),
                  const SizedBox(height: 12),
                  _buildPriceCard(),
                  const SizedBox(height: 28),

                  // ── Delivery Details ──
                  _buildSectionLabel('Delivery Details'),
                  const SizedBox(height: 16),

                  // ── Location pick buttons ──
                  _buildLocationSection(),
                  const SizedBox(height: 16),

                  // ── Phone ──
                  _ShakeWidget(
                    controller: _phoneShake,
                    child: _buildPhoneField(),
                  ),
                  if (_phoneError != null) ...[
                    const SizedBox(height: 6),
                    _buildErrorText(_phoneError!),
                  ],
                  const SizedBox(height: 16),

                  // ── Note ──
                  _buildNoteField(),
                  const SizedBox(height: 100),
                ],
              ),
            ),
          ),
          _buildPlaceOrderBar(),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────
  // LOCATION SECTION — buttons + address display
  // ─────────────────────────────────────────────
  Widget _buildLocationSection() {
    final hasAddress = _addressCtrl.text.trim().isNotEmpty;
    final hasError = _locationError != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Two pick buttons ──
        Row(
          children: [
            Expanded(
              child: _LocationPickBtn(
                icon: Icons.my_location_rounded,
                label: 'Use Current Location',
                selected: _locationMode == 1,
                loading: _locationMode == 1 && _locationLoading,
                onTap: () => _openLocationSheet(useCurrentLocation: true),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _LocationPickBtn(
                icon: Icons.map_outlined,
                label: 'Pick on Map',
                selected: _locationMode == 2,
                loading: _locationMode == 2 && _locationLoading,
                onTap: () => _openLocationSheet(useCurrentLocation: false),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // ── Address display / manual entry ──
        _ShakeWidget(
          controller: _addressShake,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: hasError
                  ? Colors.red.withOpacity(0.04)
                  : hasAddress
                  ? Colors.black.withOpacity(0.03)
                  : Colors.black.withOpacity(0.02),
              border: Border.all(
                color: hasError
                    ? Colors.redAccent
                    : hasAddress
                    ? Colors.black26
                    : Colors.black12,
                width: hasAddress ? 1.2 : 1,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: hasAddress
                // ── Shows picked address with edit option ──
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.location_on,
                        size: 16,
                        color: hasError ? Colors.redAccent : Colors.black54,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _addressCtrl.text.trim(),
                              style: const TextStyle(
                                fontSize: 13,
                                color: Colors.black87,
                                height: 1.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 6),
                            GestureDetector(
                              onTap: () {
                                setState(() {
                                  _addressCtrl.clear();
                                  _locationMode = 0;
                                  _locationError = null;
                                });
                              },
                              child: const Text(
                                'Change address',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Colors.black45,
                                  decoration: TextDecoration.underline,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  )
                // ── Placeholder when nothing picked ──
                : Row(
                    children: [
                      Icon(
                        Icons.location_on_outlined,
                        size: 16,
                        color: hasError ? Colors.redAccent : Colors.black26,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'No address selected yet',
                        style: TextStyle(
                          fontSize: 13,
                          color: hasError ? Colors.redAccent : Colors.black38,
                        ),
                      ),
                    ],
                  ),
          ),
        ),

        // ── Error message ──
        if (hasError) ...[
          const SizedBox(height: 6),
          _buildErrorText(_locationError!),
        ],

        // ── Manual type option ──
        if (!hasAddress) ...[
          const SizedBox(height: 8),
          GestureDetector(
            onTap: () => _showManualAddressSheet(),
            child: const Row(
              children: [
                Icon(Icons.edit_outlined, size: 13, color: Colors.black38),
                SizedBox(width: 5),
                Text(
                  'Or type address manually',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.black38,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  // ── Manual address bottom sheet ────────────
  void _showManualAddressSheet() {
    final ctrl = TextEditingController(text: _addressCtrl.text);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 28,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 20),
              decoration: BoxDecoration(
                color: Colors.black12,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const Text(
              'Enter Address Manually',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: Colors.black,
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: ctrl,
              maxLines: 3,
              autofocus: true,
              style: const TextStyle(fontSize: 13, color: Colors.black),
              decoration: InputDecoration(
                hintText: 'House no, street, area, city...',
                hintStyle: const TextStyle(fontSize: 13, color: Colors.black38),
                filled: true,
                fillColor: Colors.black.withOpacity(0.03),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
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
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  final text = ctrl.text.trim();
                  if (text.length >= 10) {
                    setState(() {
                      _addressCtrl.text = text;
                      _locationMode = 0;
                      _locationError = null;
                    });
                    Navigator.pop(ctx);
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.black,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  'Save Address',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────
  // BUILDERS
  // ─────────────────────────────────────────────
  Widget _buildServicePill() {
    final isInstant = widget.serviceType == ServiceType.instant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.black,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isInstant ? Icons.flash_on_rounded : Icons.calendar_today_outlined,
            color: Colors.white,
            size: 14,
          ),
          const SizedBox(width: 6),
          Text(
            isInstant ? 'Instant Pickup' : 'Scheduled Pickup',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w600,
              fontSize: 12,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionLabel(String label) {
    return Text(
      label,
      style: const TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.bold,
        color: Colors.black,
        letterSpacing: 0.1,
      ),
    );
  }

  Widget _buildErrorText(String msg) {
    return Row(
      children: [
        const Icon(Icons.info_outline, size: 13, color: Colors.redAccent),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            msg,
            style: const TextStyle(
              fontSize: 12,
              color: Colors.redAccent,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPriceCard() {
    final isInstant = widget.serviceType == ServiceType.instant;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.black12),
      ),
      child: Column(
        children: [
          _PriceRow(label: 'Items subtotal', value: _subtotal),
          if (isInstant) ...[
            const SizedBox(height: 10),
            _PriceRow(
              label: 'Instant pickup fee',
              value: _instantFee,
              sublabel: 'Priority service',
            ),
          ],
          const SizedBox(height: 10),
          _PriceRow(
            label: 'GST (5%)',
            value: _tax,
            sublabel: 'Applied on service total',
          ),
          const SizedBox(height: 10),
          _PriceRow(
            label: 'Delivery',
            value: _delivery,
            sublabel: 'Pickup & drop',
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Divider(height: 1, color: Colors.black12),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Total payable',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: Colors.black,
                ),
              ),
              Text(
                '₹${_grandTotal.toStringAsFixed(0)}',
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
    );
  }

  Widget _buildPhoneField() {
    final hasError = _phoneError != null;
    return TextFormField(
      controller: _phoneCtrl,
      keyboardType: TextInputType.phone,
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(10),
      ],
      style: const TextStyle(fontSize: 13, color: Colors.black),
      onChanged: (_) {
        if (_phoneError != null) {
          setState(() => _phoneError = null);
        }
      },
      decoration: InputDecoration(
        hintText: 'Mobile number',
        hintStyle: const TextStyle(fontSize: 13, color: Colors.black38),
        prefixIcon: Icon(
          Icons.phone_outlined,
          size: 18,
          color: hasError ? Colors.redAccent : Colors.black38,
        ),
        prefixText: '+91  ',
        prefixStyle: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: Colors.black54,
        ),
        filled: true,
        fillColor: hasError
            ? Colors.red.withOpacity(0.04)
            : Colors.black.withOpacity(0.03),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        enabledBorder: OutlineInputBorder(
          borderSide: BorderSide(
            color: hasError ? Colors.redAccent : Colors.black12,
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        focusedBorder: OutlineInputBorder(
          borderSide: BorderSide(
            color: hasError ? Colors.redAccent : Colors.black,
            width: 1.5,
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  Widget _buildNoteField() {
    return TextFormField(
      controller: _noteCtrl,
      maxLines: 2,
      style: const TextStyle(fontSize: 13, color: Colors.black),
      decoration: InputDecoration(
        hintText: 'Special instructions (optional)',
        hintStyle: const TextStyle(fontSize: 13, color: Colors.black38),
        prefixIcon: const Icon(
          Icons.notes_rounded,
          size: 18,
          color: Colors.black38,
        ),
        filled: true,
        fillColor: Colors.black.withOpacity(0.03),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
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
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  Widget _buildPlaceOrderBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 30),
      decoration: const BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black12,
            blurRadius: 10,
            offset: Offset(0, -3),
          ),
        ],
      ),
      child: SizedBox(
        width: double.infinity,
        child: ElevatedButton(
          onPressed: _placing ? null : _placeOrder,
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
            disabledBackgroundColor: Colors.black12,
            disabledForegroundColor: Colors.black38,
            padding: const EdgeInsets.symmetric(vertical: 15),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            elevation: 0,
          ),
          child: _placing
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2,
                  ),
                )
              : Text(
                  'Place Order  ·  ₹${_grandTotal.toStringAsFixed(0)}',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.2,
                  ),
                ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
// LOCATION PICK BUTTON
// ─────────────────────────────────────────────
class _LocationPickBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final bool loading;
  final VoidCallback onTap;

  const _LocationPickBtn({
    required this.icon,
    required this.label,
    required this.selected,
    required this.loading,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: loading ? null : onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
        decoration: BoxDecoration(
          color: selected ? Colors.black : Colors.white,
          border: Border.all(
            color: selected ? Colors.black : Colors.black26,
            width: selected ? 1.5 : 1,
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            loading
                ? SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: selected ? Colors.white : Colors.black54,
                    ),
                  )
                : Icon(
                    icon,
                    size: 15,
                    color: selected ? Colors.white : Colors.black54,
                  ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: selected ? Colors.white : Colors.black54,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
// ORDER ITEM TILE
// ─────────────────────────────────────────────
class _OrderItemTile extends StatelessWidget {
  final CartItem item;
  const _OrderItemTile({required this.item});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.black12),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.05),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(item.cloth.icon, size: 18, color: Colors.black54),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.cloth.name,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Colors.black,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${item.gender.name[0].toUpperCase()}${item.gender.name.substring(1)}  ·  ${item.ironType.label}',
                  style: const TextStyle(fontSize: 11, color: Colors.black45),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '₹${item.totalPrice.toStringAsFixed(0)}',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: Colors.black,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'x${item.quantity}',
                style: const TextStyle(fontSize: 11, color: Colors.black38),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────
// PRICE ROW
// ─────────────────────────────────────────────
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
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 80,
                height: 80,
                decoration: const BoxDecoration(
                  color: Colors.black,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_rounded,
                  color: Colors.white,
                  size: 42,
                ),
              ),
              const SizedBox(height: 28),
              const Text(
                'Order Placed',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Colors.black,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Your clothes will be picked up shortly.\nWe\'ll keep you updated.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.black45,
                  height: 1.6,
                ),
              ),
              const SizedBox(height: 24),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.05),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.receipt_long_outlined,
                      size: 15,
                      color: Colors.black45,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Order #${orderId.substring(0, 8).toUpperCase()}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.black54,
                        letterSpacing: 0.5,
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
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'Back to Home',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.2,
                    ),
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
