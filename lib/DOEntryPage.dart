import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:geolocator/geolocator.dart';
import 'package:salesautomation_V4/databases/do_master_dao.dart';
import 'package:salesautomation_V4/model/do_master.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'model/Shop.dart';
import 'model/route.dart';
import 'repositories/route_repository.dart';
import 'repositories/shop_repository.dart';
import 'databases/route_dao.dart';

class DOEntryPage extends StatefulWidget {
  final Shop? selectedShop;

  const DOEntryPage({Key? key, this.selectedShop}) : super(key: key);

  @override
  _DOEntryPageState createState() => _DOEntryPageState();
}

class _DOEntryPageState extends State<DOEntryPage> {
  final ShopRepository shopRepository = ShopRepository();

  Shop? selectedShop;
  List<Shop> _shops = [];

  final TextEditingController distanceController = TextEditingController();
  final TextEditingController dateController = TextEditingController();

  Position? _currentPosition;
  bool _isCalculatingDistance = false;

  DoMasterDao doMasterDao = DoMasterDao();

  @override
  void initState() {
    super.initState();
    // Set default date to today
    final now = DateTime.now();
    final formatter = DateFormat('yyyy-MM-dd HH:mm:ss');
    dateController.text = formatter.format(now);

    // Get current location
    _getCurrentLocation();

    // Load shops based on route_id from SharedPreferences
    _loadShopsFromPrefs();

    // If a shop was passed in, set it as selected
    if (widget.selectedShop != null) {
      selectedShop = widget.selectedShop;
      _calculateDistance();
    }
  }

  // Load shops directly from database filtered by route_id from SharedPreferences
  Future<void> _loadShopsFromPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final routeId = prefs.getString('route_id');
    if (routeId != null) {
      final shops = await shopRepository.getShopsByRouteId(routeId);
      setState(() {
        _shops = shops;
      });
    }
  }

  // Get current location
  Future<void> _getCurrentLocation() async {
    try {
      // Check for location permission
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          // Handle permission denied
          return;
        }
      }

      // Get current position
      Position position = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high);

      setState(() {
        _currentPosition = position;
      });
    } catch (e) {
      print('Error getting location: $e');
    }
  }

  // Calculate distance between current location and selected shop
  Future<void> _calculateDistance() async {
    if (selectedShop == null || _currentPosition == null) {
      return;
    }

    setState(() {
      _isCalculatingDistance = true;
    });

    try {
      // Parse shop latitude and longitude
      double shopLat = double.parse(selectedShop!.latitude);
      double shopLng = double.parse(selectedShop!.longitude);

      // Calculate distance
      double distanceInMeters = await Geolocator.distanceBetween(
          _currentPosition!.latitude,
          _currentPosition!.longitude,
          shopLat,
          shopLng);

      // Convert to kilometers and round to 2 decimal places
      double distanceInKm = distanceInMeters / 1000;

      setState(() {
        distanceController.text = distanceInKm.toStringAsFixed(2);
        _isCalculatingDistance = false;
      });
    } catch (e) {
      print('Error calculating distance: $e');
      setState(() {
        _isCalculatingDistance = false;
      });
    }
  }

  // Show No Order Dialog
  void _showNoOrderDialog() {
    String? selectedReason;
    final TextEditingController otherController = TextEditingController();

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: Text(
                'Select No Order Reason',
                style: TextStyle(color: Color(0xFF0069b5), fontSize: 18),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<String>(
                      decoration: InputDecoration(
                        labelText: 'Reason',
                        border: OutlineInputBorder(),
                        contentPadding:
                            EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      ),
                      value: selectedReason,
                      items: [
                        'DB stock not available',
                        'Insufficient funds',
                        'Owner not available',
                        'Products available',
                        'Temporary Close',
                        'Other'
                      ].map((reason) {
                        return DropdownMenuItem(
                          value: reason,
                          child: Text(reason, style: TextStyle(fontSize: 14)),
                        );
                      }).toList(),
                      onChanged: (value) {
                        setState(() {
                          selectedReason = value;
                        });
                      },
                    ),
                    if (selectedReason == 'Other') ...[
                      SizedBox(height: 16),
                      TextField(
                        controller: otherController,
                        decoration: InputDecoration(
                          labelText: 'Please specify',
                          border: OutlineInputBorder(),
                          contentPadding:
                              EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        ),
                        maxLines: 2,
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text('Cancel', style: TextStyle(color: Colors.grey)),
                ),
                ElevatedButton(
                  onPressed: selectedReason == null
                      ? null
                      : () async {
                          String finalReason = selectedReason == 'Other'
                              ? otherController.text
                              : selectedReason!;

                          if (selectedReason == 'Other' &&
                              finalReason.trim().isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                  content: Text('Please specify the reason')),
                            );
                            return;
                          }

                          DoMaster noOrderDo = DoMaster(
                              doNo: '',
                              shopId: selectedShop!.dealerCode,
                              doDate: DateFormat('yyyy-MM-dd HH:mm:ss')
                                  .format(DateTime.now()),
                              status: 'CHECKED',
                              sentStatus: '0',
                              tradeOfferApplied: '0',
                              endLatitude: '',
                              endLongitude: '',
                              type: 'NO_ORDER',
                              note: finalReason);

                          int result =
                              await doMasterDao.insertDoMaster(noOrderDo);
                          if (result > 0) {
                            Navigator.pop(context); // Close dialog
                            Navigator.pushReplacementNamed(
                                context, '/navigation');
                          } else {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                  content: Text('Failed to record No Order')),
                            );
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Color(0xFF0069b5),
                    foregroundColor: Colors.white,
                  ),
                  child: Text('Submit'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: Padding(
          padding: const EdgeInsets.all(8.0),
          child: InkWell(
            onTap: () => Navigator.pop(context),
            borderRadius: BorderRadius.circular(50),
            child: Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: const Icon(Icons.chevron_left, color: Colors.black),
            ),
          ),
        ),
        title: const Text(
          'DO Entry',
          style: TextStyle(
            color: Colors.black,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
      ),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Shop Selection
            const Text(
              'Shop List',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: Colors.black,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFFF5F5F5),
                borderRadius: BorderRadius.circular(12),
              ),
              child: DropdownButtonFormField<Shop>(
                decoration: InputDecoration(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  border: InputBorder.none,
                  hintText: 'Select Shop',
                  hintStyle: TextStyle(color: Colors.grey[400]),
                ),
                value: selectedShop,
                icon: const Icon(Icons.keyboard_arrow_down, color: Colors.grey),
                isExpanded: true,
                items: _shops.map((shop) {
                  return DropdownMenuItem<Shop>(
                    value: shop,
                    child: Text(
                      '${shop.shopName} (${shop.dealerCode})',
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                }).toList(),
                onChanged: (Shop? newValue) {
                  setState(() {
                    selectedShop = newValue;
                  });
                  _calculateDistance();
                },
              ),
            ),

            // Distance Meter
            const SizedBox(height: 24),
            const Text(
              'Distance Meter',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: Colors.black,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFFF5F5F5),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Stack(
                alignment: Alignment.centerRight,
                children: [
                  TextField(
                    controller: distanceController,
                    decoration: InputDecoration(
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 16),
                      border: InputBorder.none,
                      hintText: 'Distance in km',
                      hintStyle: TextStyle(color: Colors.grey[400]),
                      suffixText: 'km',
                      suffixStyle: const TextStyle(color: Colors.grey),
                    ),
                    keyboardType: TextInputType.number,
                    readOnly: true,
                  ),
                  if (_isCalculatingDistance)
                    const Padding(
                      padding: EdgeInsets.only(right: 16.0),
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // Action Buttons
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: () async {
                      DoMaster newDoMaster = DoMaster(
                          doNo: '',
                          shopId: selectedShop!.dealerCode,
                          doDate: DateFormat('yyyy-MM-dd HH:mm:ss')
                              .format(DateTime.now()),
                          status: 'PENDING',
                          sentStatus: '0',
                          tradeOfferApplied: '0',
                          endLatitude: '',
                          endLongitude: '',
                          note: null);

                      // Insert the DoMaster object into the database
                      int result =
                          await doMasterDao.insertDoMaster(newDoMaster);
                      newDoMaster.doOfflineId = result;

                      // Check if the insertion was successful
                      if (result > 0) {
                        Navigator.pushNamed(
                          context,
                          '/addorder',
                          arguments: {
                            'doOfflineId':
                                newDoMaster, // Pass the DoMaster object
                            'shopId': selectedShop, // Pass the Shop object
                          },
                        );
                      } else {
                        print('Failed to insert record');
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF198754),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 0,
                    ),
                    child: const Text(
                      'Get Order',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () async {
                      if (selectedShop != null) {
                        _showNoOrderDialog();
                      } else {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              content: Text('Please select a shop first')),
                        );
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFE53935),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 0,
                    ),
                    child: const Text(
                      'No Order',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),

            const Spacer(),
            const SizedBox(height: 16),
            // Home Navigation Button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.pushReplacementNamed(context, '/navigation');
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0069b5),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 0,
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.home, size: 20),
                    SizedBox(width: 8),
                    Text(
                      'Home',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    distanceController.dispose();
    dateController.dispose();
    super.dispose();
  }
}
