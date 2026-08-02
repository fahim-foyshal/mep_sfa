import 'package:flutter/material.dart';
import 'package:salesautomation_V4/do_list.dart';
import 'package:salesautomation_V4/unroute_wise_screen.dart';
import '../repositories/route_repository.dart';
import '../repositories/shop_repository.dart';
import '../model/route.dart';
import '../model/Shop.dart';
import 'databases/route_dao.dart';
import 'api_service.dart';
import 'databases/do_master_dao.dart';
import 'model/do_master.dart';
import 'package:intl/intl.dart';

class SelectShopPage extends StatefulWidget {
  const SelectShopPage({Key? key}) : super(key: key);

  @override
  _SelectShopPageState createState() => _SelectShopPageState();
}

class _SelectShopPageState extends State<SelectShopPage> {
  final RouteRepository routeRepository = RouteRepository(RouteDao());
  final ShopRepository shopRepository = ShopRepository();

  String? _selectedRoute;
  Shop? _selectedShop;
  List<Shop> _availableShops = [];
  List<SsRoute> _routes = [];
  bool _isSyncing = false;

  final DoMasterDao doMasterDao = DoMasterDao();

  @override
  void initState() {
    super.initState();
    _loadRoutes();
  }

  Future<void> _loadRoutes() async {
    final routes = await routeRepository.getAllRoutes();
    setState(() {
      _routes = routes;
    });
  }

  Future<void> _loadShops(String routeId) async {
    final shops = await shopRepository.getAllShops();
    final filteredShops =
        shops.where((shop) => shop.routeId == routeId).toList();
    setState(() {
      _availableShops = filteredShops;
      _selectedShop = null;
    });
  }

  Future<void> _syncData() async {
    try {
      // Show overlay loading
      _showLoadingOverlay(context);

      ApiService apiService = ApiService();
      final success = await apiService.syncDataToApi((loading) {
        setState(() {
          _isSyncing = loading;
        });
      });

      // Remove overlay loading
      Navigator.of(context, rootNavigator: true).pop();

      // Show snackbar with result
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(success
              ? 'Data synchronized successfully'
              : 'Data synchronization failed'),
          backgroundColor: success ? Colors.green : Colors.red,
        ),
      );
    } catch (e) {
      // Remove overlay loading in case of any unexpected error
      Navigator.of(context, rootNavigator: true).pop();

      // Show error snackbar
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error during synchronization: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  // Custom method to show loading overlay
  void _showLoadingOverlay(BuildContext context) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return const Center(
          child: SizedBox(
            width: 100,
            height: 100,
            child: Card(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 10),
                  Text('Syncing...'),
                ],
              ),
            ),
          ),
        );
      },
    );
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
                              shopId: _selectedShop!.dealerCode,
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
          'Select Shop',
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
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Route Dropdown
              const Text(
                'Route',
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
                child: DropdownButtonFormField<String>(
                  decoration: InputDecoration(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    border: InputBorder.none,
                    hintText: 'Select Route',
                    hintStyle: TextStyle(color: Colors.grey[400]),
                  ),
                  value: _selectedRoute,
                  icon:
                      const Icon(Icons.keyboard_arrow_down, color: Colors.grey),
                  isExpanded: true,
                  items: _routes.map((route) {
                    return DropdownMenuItem<String>(
                      value: route.routeId.toString(),
                      child: Text(route.routeName),
                    );
                  }).toList(),
                  onChanged: (value) {
                    setState(() {
                      _selectedRoute = value;
                      _loadShops(value!);
                    });
                  },
                ),
              ),
              const SizedBox(height: 24.0),

              // Shop Dropdown
              const Text(
                'Shop',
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
                  value: _selectedShop,
                  icon:
                      const Icon(Icons.keyboard_arrow_down, color: Colors.grey),
                  isExpanded: true,
                  items: _availableShops.map((shop) {
                    return DropdownMenuItem<Shop>(
                      value: shop,
                      child: Text(
                        '${shop.shopName} (${shop.dealerCode})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  }).toList(),
                  onChanged: (value) {
                    setState(() {
                      _selectedShop = value;
                    });
                  },
                ),
              ),
              const SizedBox(height: 24.0),

              Row(
                children: [
                  Expanded(
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF198754),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12.0),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        elevation: 0,
                      ),
                      onPressed: () async {
                        if (_selectedShop != null) {
                          DoMaster newDoMaster = DoMaster(
                            doNo: '',
                            shopId: _selectedShop!.dealerCode,
                            doDate: DateFormat('yyyy-MM-dd HH:mm:ss')
                                .format(DateTime.now()),
                            status: 'PENDING',
                            sentStatus: '0',
                            tradeOfferApplied: '0',
                            endLatitude: '',
                            endLongitude: '',
                            note: null,
                          );
                          int result =
                              await doMasterDao.insertDoMaster(newDoMaster);
                          newDoMaster.doOfflineId = result;
                          if (result > 0) {
                            Navigator.pushNamed(
                              context,
                              '/addorder',
                              arguments: {
                                'doOfflineId': newDoMaster,
                                'shopId': _selectedShop,
                              },
                            );
                          } else {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('Failed to create order')),
                            );
                          }
                        }
                      },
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
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFE53935),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12.0),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        elevation: 0,
                      ),
                      onPressed: () {
                        if (_selectedShop != null) {
                          _showNoOrderDialog();
                        } else {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text('Please select a shop first')),
                          );
                        }
                      },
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
            ],
          ),
        ),
      ),
      bottomNavigationBar: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        selectedItemColor: Color(0xFF0069b5),
        unselectedItemColor: Colors.grey,
        backgroundColor: Colors.white,
        items: [
          BottomNavigationBarItem(
            icon: Icon(Icons.home),
            label: 'Home',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.inventory_2),
            label: 'Order',
          ),
        ],
        onTap: (int index) {
          switch (index) {
            case 0:
              Navigator.pushReplacementNamed(context, '/navigation');
              break;
            case 1:
              break;
          }
        },
      ),
    );
  }
}
