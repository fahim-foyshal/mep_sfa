import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:permission_handler/permission_handler.dart' as perm;
import 'package:geolocator/geolocator.dart';
import 'package:path_provider/path_provider.dart';
import 'package:open_file/open_file.dart';
import 'package:salesautomation_V4/DatabaseHelper.dart';
// Updated to use UserDatabaseHelper
import 'package:salesautomation_V4/login_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

class Homepage extends StatefulWidget {
  const Homepage({Key? key}) : super(key: key);

  @override
  State<Homepage> createState() => _HomepageState();
}

class _HomepageState extends State<Homepage> with WidgetsBindingObserver {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  late InAppWebViewController _webViewController;
  bool _noInternetError = false;
  bool _isLoading = true;
  Timer? _locationPermissionTimer;
  Position? _currentPosition;
  static const MethodChannel locationChannel =
      MethodChannel('locationPlatform');
  static const EventChannel eventChannel =
      EventChannel('com.example.salesautomation_v4');
  StreamSubscription? _subscription;
  String? _username;
  bool _usercreated = false;
  String? _password;
  bool _flutterLoginShown = false;

  // Track navigation history to avoid cache issues
  List<String> _navigationHistory = [];
  String? _currentUrl;

  // Function to initialize and listen to event channel
  void startListening() {
    _subscription = eventChannel.receiveBroadcastStream().listen(
      (dynamic event) {
        print('Received event: $event');
        final coordinates = event.split(',');
        if (coordinates.length == 2) {
          final latitude = double.tryParse(coordinates[0].trim());
          final longitude = double.tryParse(coordinates[1].trim());
          if (latitude != null && longitude != null) {
            if (_username != null) {}
          }
        }
      },
      onError: (dynamic error) {
        print('Error occurred: $error');
      },
    );
  }

  // Function to call method on the method channel
  Future<void> getLocation() async {
    try {
      await locationChannel.invokeMethod('getLocation');
    } on PlatformException catch (e) {
      print('Failed to get location: ${e.message}');
    }
  }

  // Function to stop location service using method channel
  Future<void> stopLocation() async {
    try {
      await locationChannel.invokeMethod('stopLocation');
    } on PlatformException catch (e) {
      print('Failed to stop location: ${e.message}');
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initializeApp();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);

    // When app comes to foreground, check location immediately
    if (state == AppLifecycleState.resumed) {
      print('App resumed - checking location');
      _checkLocationStatus();
    }
  }

  Future<void> _initializeApp() async {
    await _requestPermissions();
    await UserDatabaseHelper().database; // 🔧 Ensures table is created
    startListening();
    await getLocation();
    _startLocationPermissionCheck();
  }

  Future<void> _initialize() async {
    // await DatabaseHelper().setUsername('default'); // Setting initial value
  }

  Future<void> _updateUsername(String newUsername) async {
    print('Saving username: $newUsername');
    await UserDatabaseHelper().insertUsername(newUsername);
    setState(() {
      _usercreated = true;
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _locationPermissionTimer?.cancel();
    _subscription?.cancel();
    super.dispose();
  }

  void send_Data_to_mysql_Database(double latitude, double longitude) async {
    print('username');

    final apiUrl =
        'https://apps.aksiderp.com/app/mobile/auth/ssApp/secApps.php';
    final dio = Dio();

    final jsonData = [
      {
        "latitude": latitude.toString(),
        "longitude": longitude.toString(),
        "user_id": _username
      }
    ];

    try {
      final response = await dio.post(
        apiUrl,
        data: jsonData,
        options: Options(
          headers: {'Content-Type': 'application/json'},
        ),
      );

      if (response.statusCode == 200) {
        print('success');
      } else {
        print('Failed to fetch data. Status code: ${response.statusCode}');
      }
    } catch (error) {
      print('Error: $error');
    }
  }

  void _getLocationUpdates() {
    Geolocator.getPositionStream().listen((Position position) {
      setState(() {
        _currentPosition = position;
      });
      _sendLocationToServer(position);
    });
  }

  void _sendLocationToServer(Position position) {
    // databaseReference.child('users/user1/location').set({
    //   'latitude': position.latitude,
    //   'longitude': position.longitude,
    // });
  }

  // Generate Excel file from extracted table data
  Future<void> _generateExcelFromData(String jsonData) async {
    try {
      // Show loading dialog
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (BuildContext context) {
          return const AlertDialog(
            content: Row(
              children: [
                CircularProgressIndicator(),
                SizedBox(width: 20),
                Text("Generating Excel..."),
              ],
            ),
          );
        },
      );

      // Parse the JSON data
      final List<dynamic> data = jsonDecode(jsonData);

      // Create CSV content (simple format that Excel can open)
      String csvContent = '';
      for (int i = 0; i < data.length; i++) {
        List<dynamic> row = data[i];
        List<String> escapedRow = row.map((cell) {
          String cellStr = cell.toString();
          // Escape commas and quotes
          if (cellStr.contains(',') ||
              cellStr.contains('"') ||
              cellStr.contains('\n')) {
            cellStr = '"${cellStr.replaceAll('"', '""')}"';
          }
          return cellStr;
        }).toList();

        csvContent += escapedRow.join(',') + '\n';
      }

      // Save the file
      Directory? directory;
      if (Platform.isAndroid) {
        directory = await getExternalStorageDirectory();
        final downloadDir = Directory('${directory!.path}/Download');
        if (!await downloadDir.exists()) {
          await downloadDir.create(recursive: true);
        }
        directory = downloadDir;
      } else {
        directory = await getApplicationDocumentsDirectory();
      }

      final filename =
          'order_report_${DateTime.now().millisecondsSinceEpoch}.csv';
      final filePath = '${directory.path}/$filename';
      final file = File(filePath);
      await file.writeAsString(csvContent, encoding: utf8);

      // Close loading dialog
      Navigator.of(context).pop();

      // Show success message
      showDialog(
        context: context,
        builder: (BuildContext context) {
          return AlertDialog(
            title: const Text('Excel Export Complete'),
            content: Text(
                'File saved as: $filename\n(CSV format compatible with Excel)'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('OK'),
              ),
              TextButton(
                onPressed: () {
                  Navigator.of(context).pop();
                  OpenFile.open(filePath);
                },
                child: const Text('Open'),
              ),
            ],
          );
        },
      );
    } catch (e) {
      Navigator.of(context).pop();
      showDialog(
        context: context,
        builder: (BuildContext context) {
          return AlertDialog(
            title: const Text('Excel Generation Failed'),
            content: Text('Error: $e'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('OK'),
              ),
            ],
          );
        },
      );
    }
  }

  // Generate PDF file from extracted report data
  Future<void> _generatePdfFromData(String jsonData) async {
    try {
      // Show loading dialog
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (BuildContext context) {
          return const AlertDialog(
            content: Row(
              children: [
                CircularProgressIndicator(),
                SizedBox(width: 20),
                Text("Generating PDF..."),
              ],
            ),
          );
        },
      );

      // Parse the JSON data
      final Map<String, dynamic> data = jsonDecode(jsonData);

      // Create simple text-based PDF content
      String pdfContent = 'ORDER WISE REPORT\n';
      pdfContent += '=' * 50 + '\n\n';

      // Add purchaser details
      if (data['purchaser'] != null) {
        pdfContent += 'PURCHASER DETAILS:\n';
        pdfContent += '-' * 20 + '\n';
        Map<String, dynamic> purchaser = data['purchaser'];
        purchaser.forEach((key, value) {
          pdfContent += '$key: $value\n';
        });
        pdfContent += '\n';
      }

      // Add supplier details
      if (data['supplier'] != null) {
        pdfContent += 'SUPPLIER DETAILS:\n';
        pdfContent += '-' * 20 + '\n';
        Map<String, dynamic> supplier = data['supplier'];
        supplier.forEach((key, value) {
          pdfContent += '$key: $value\n';
        });
        pdfContent += '\n';
      }

      // Add product details
      if (data['products'] != null) {
        pdfContent += 'ORDER ITEMS:\n';
        pdfContent += '-' * 20 + '\n';
        List<dynamic> products = data['products'];

        for (int i = 0; i < products.length; i++) {
          List<dynamic> row = products[i];
          if (i == 0) {
            // Headers
            pdfContent += row.join(' | ') + '\n';
            pdfContent += '-' * 50 + '\n';
          } else {
            // Data rows
            pdfContent += row.join(' | ') + '\n';
          }
        }
      }

      // Save the file as text (can be opened by many apps)
      Directory? directory;
      if (Platform.isAndroid) {
        directory = await getExternalStorageDirectory();
        final downloadDir = Directory('${directory!.path}/Download');
        if (!await downloadDir.exists()) {
          await downloadDir.create(recursive: true);
        }
        directory = downloadDir;
      } else {
        directory = await getApplicationDocumentsDirectory();
      }

      final filename =
          'order_wise_report_${DateTime.now().millisecondsSinceEpoch}.txt';
      final filePath = '${directory.path}/$filename';
      final file = File(filePath);
      await file.writeAsString(pdfContent, encoding: utf8);

      // Close loading dialog
      Navigator.of(context).pop();

      // Show success message
      showDialog(
        context: context,
        builder: (BuildContext context) {
          return AlertDialog(
            title: const Text('PDF Export Complete'),
            content: Text(
                'File saved as: $filename\n(Text format - can be converted to PDF)'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('OK'),
              ),
              TextButton(
                onPressed: () {
                  Navigator.of(context).pop();
                  OpenFile.open(filePath);
                },
                child: const Text('Open'),
              ),
            ],
          );
        },
      );
    } catch (e) {
      Navigator.of(context).pop();
      showDialog(
        context: context,
        builder: (BuildContext context) {
          return AlertDialog(
            title: const Text('PDF Generation Failed'),
            content: Text('Error: $e'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('OK'),
              ),
            ],
          );
        },
      );
    }
  }

  // Handle direct base64 downloads (for JS library overrides)
  Future<void> _handleBase64Download(
      String base64Data, String filename, String mimeType) async {
    try {
      // Show loading dialog
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (BuildContext context) {
          return const AlertDialog(
            content: Row(
              children: [
                CircularProgressIndicator(),
                SizedBox(width: 20),
                Text("Saving file..."),
              ],
            ),
          );
        },
      );

      // Get the app's document directory
      Directory? directory;
      if (Platform.isAndroid) {
        directory = await getExternalStorageDirectory();
        final downloadDir = Directory('${directory!.path}/Download');
        if (!await downloadDir.exists()) {
          await downloadDir.create(recursive: true);
        }
        directory = downloadDir;
      } else {
        directory = await getApplicationDocumentsDirectory();
      }

      final filePath = '${directory.path}/$filename';

      // Decode base64 and save to file
      final bytes = base64Decode(base64Data);
      final file = File(filePath);
      await file.writeAsBytes(bytes);

      // Close loading dialog
      Navigator.of(context).pop();

      // Show success message and option to open file
      showDialog(
        context: context,
        builder: (BuildContext context) {
          return AlertDialog(
            title: const Text('Download Complete'),
            content: Text('File saved to: $filename'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('OK'),
              ),
              TextButton(
                onPressed: () {
                  Navigator.of(context).pop();
                  OpenFile.open(filePath);
                },
                child: const Text('Open'),
              ),
            ],
          );
        },
      );
    } catch (e) {
      // Close loading dialog if still open
      Navigator.of(context).pop();

      // Show error message
      showDialog(
        context: context,
        builder: (BuildContext context) {
          return AlertDialog(
            title: const Text('Download Failed'),
            content: Text('Error: $e'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('OK'),
              ),
            ],
          );
        },
      );
    }
  }

  // Handle file downloads
  Future<void> _handleDownload(String url, String filename) async {
    try {
      // Show loading dialog
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (BuildContext context) {
          return const AlertDialog(
            content: Row(
              children: [
                CircularProgressIndicator(),
                SizedBox(width: 20),
                Text("Downloading..."),
              ],
            ),
          );
        },
      );

      // Get the app's document directory
      Directory? directory;
      if (Platform.isAndroid) {
        // For Android, use external storage
        directory = await getExternalStorageDirectory();
        // Create Downloads folder if it doesn't exist
        final downloadDir = Directory('${directory!.path}/Download');
        if (!await downloadDir.exists()) {
          await downloadDir.create(recursive: true);
        }
        directory = downloadDir;
      } else {
        // For iOS, use document directory
        directory = await getApplicationDocumentsDirectory();
      }

      final filePath = '${directory.path}/$filename';

      // Download the file
      final dio = Dio();
      await dio.download(url, filePath);

      // Close loading dialog
      Navigator.of(context).pop();

      // Show success message and option to open file
      showDialog(
        context: context,
        builder: (BuildContext context) {
          return AlertDialog(
            title: const Text('Download Complete'),
            content: Text('File saved to: $filename'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('OK'),
              ),
              TextButton(
                onPressed: () {
                  Navigator.of(context).pop();
                  OpenFile.open(filePath);
                },
                child: const Text('Open'),
              ),
            ],
          );
        },
      );
    } catch (e) {
      // Close loading dialog if still open
      Navigator.of(context).pop();

      // Show error message
      showDialog(
        context: context,
        builder: (BuildContext context) {
          return AlertDialog(
            title: const Text('Download Failed'),
            content: Text('Error: $e'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('OK'),
              ),
            ],
          );
        },
      );
    }
  }

  void _redirectToFlutterLoginIfNeeded(WebUri? url) {
    final u = url?.toString().toLowerCase() ?? '';
    final shouldRedirect = u.contains('offline_do.php');
    if (shouldRedirect) {
      _flutterLoginShown = true;
      Navigator.pushNamed(context, '/login');
    }
  }

  Future<void> _handleBackNavigation() async {
    try {
      // Get the current URL first
      final currentUrl = await _webViewController.getUrl();
      print('Current URL before back: $currentUrl');

      // Check if we can go back
      if (await _webViewController.canGoBack()) {
        // Clear the navigation history to force a fresh load
        await _webViewController.clearHistory();

        // If we have a previous URL in our history, load it directly
        if (_navigationHistory.length > 1) {
          // Remove current URL
          _navigationHistory.removeLast();
          // Get previous URL
          final previousUrl = _navigationHistory.last;
          print('Loading previous URL: $previousUrl');

          // Load the previous URL directly instead of using goBack
          await _webViewController.loadUrl(
              urlRequest: URLRequest(url: WebUri(previousUrl)));
        } else {
          // Fallback to home page if no history
          print('No history available, loading home page');
          await _webViewController.loadUrl(
              urlRequest: URLRequest(
                  url: WebUri(
                      'https://mepgrouperp.com/sss/sec_mobile_app/main/home.php')));
        }
      }
    } catch (e) {
      print('Error in back navigation: $e');
      // On error, reload current page
      _webViewController.reload();
    }
  }

  // NEW: Check location status immediately
  Future<void> _checkLocationStatus() async {
    try {
      // Check if location service is enabled
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();

      print('Location service check - Enabled: $serviceEnabled');

      if (!serviceEnabled) {
        print('Location service is disabled - closing app');
        _showLocationDisabledDialog();
        return;
      }

      // Also check permission status
      LocationPermission permission = await Geolocator.checkPermission();
      print('Location permission status: $permission');

      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        print('Location permission denied - closing app');
        _showLocationDisabledDialog();
      }
    } catch (e) {
      print('Error checking location status: $e');
    }
  }

  // NEW: Show dialog before closing app
  void _showLocationDisabledDialog() {
    SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: () async {
        if (_flutterLoginShown) {
          _flutterLoginShown = false;
          return true;
        }

        if (await _webViewController.canGoBack()) {
          await _handleBackNavigation();
          return false;
        }
        return true;
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(''),
          backgroundColor: const Color(0xFF0069b5),
          toolbarHeight: 2.0,
        ),
        key: _scaffoldKey,
        body: Stack(
          children: [
            if (!_noInternetError)
              InAppWebView(
                initialUrlRequest: URLRequest(
                    url: WebUri(
                        'https://mepgrouperp.com/sss/sec_mobile_app/main/home.php')),
                initialSettings: InAppWebViewSettings(
                  javaScriptEnabled: true,
                  mediaPlaybackRequiresUserGesture: false,
                  cacheEnabled: true,
                  cacheMode: CacheMode.LOAD_CACHE_ELSE_NETWORK,
                  domStorageEnabled: true,
                  databaseEnabled: true,
                  useWideViewPort: true,
                  loadWithOverviewMode: true,
                  javaScriptCanOpenWindowsAutomatically: true,
                  allowFileAccessFromFileURLs: true,
                  allowUniversalAccessFromFileURLs: true,
                  thirdPartyCookiesEnabled: true,
                  mixedContentMode: MixedContentMode.MIXED_CONTENT_ALWAYS_ALLOW,
                  useOnDownloadStart: true, // Enable download handling
                ),

                // Handle download requests
                onDownloadStartRequest:
                    (controller, downloadStartRequest) async {
                  print("Download started: ${downloadStartRequest.url}");

                  // Extract filename from URL or use a default name
                  String filename = downloadStartRequest.suggestedFilename ??
                      downloadStartRequest.url.toString().split('/').last;

                  // If filename doesn't have extension, try to get it from content type
                  if (!filename.contains('.') &&
                      downloadStartRequest.mimeType != null) {
                    String extension = _getExtensionFromMimeType(
                        downloadStartRequest.mimeType!);
                    filename += extension;
                  }

                  await _handleDownload(
                      downloadStartRequest.url.toString(), filename);
                },

                onGeolocationPermissionsShowPrompt:
                    (InAppWebViewController controller, String origin) async {
                  return GeolocationPermissionShowPromptResponse(
                    origin: origin,
                    allow: true,
                    retain: true,
                  );
                },
                androidOnPermissionRequest: (InAppWebViewController controller,
                    String origin, List<String> resources) async {
                  return PermissionRequestResponse(
                      resources: resources,
                      action: PermissionRequestResponseAction.GRANT);
                },
                shouldOverrideUrlLoading: (controller, navigationAction) async {
                  final url = navigationAction.request.url?.toString();
                  print('Navigation to: $url');
                  print(
                      'Is for main frame: ${navigationAction.isForMainFrame}');
                  print('Navigation type: ${navigationAction.navigationType}');

                  _redirectToFlutterLoginIfNeeded(navigationAction.request.url);
                  return NavigationActionPolicy.ALLOW;
                },
                onWebViewCreated: (controller) {
                  _webViewController = controller;
                  print('WebView created');
                },
                onLoadStart: (controller, url) {
                  print('Load started: $url');
                  setState(() {
                    _isLoading = true;
                  });
                },
                onLoadStop: (controller, url) async {
                  print('Load stopped: $url');

                  setState(() {
                    _isLoading = false;
                  });

                  // Track navigation history - only add if it's different from the last URL
                  final urlString = url?.toString() ?? '';
                  if (urlString.isNotEmpty &&
                      (_navigationHistory.isEmpty ||
                          _navigationHistory.last != urlString)) {
                    _navigationHistory.add(urlString);
                    _currentUrl = urlString;
                    print('Navigation history: $_navigationHistory');
                  }

                  _redirectToFlutterLoginIfNeeded(url);

                  // Register JavaScript handlers for Excel and PDF generation
                  _webViewController.addJavaScriptHandler(
                    handlerName: 'excelExport',
                    callback: (args) async {
                      if (args.isNotEmpty) {
                        await _generateExcelFromData(args[0].toString());
                      }
                      return true;
                    },
                  );

                  _webViewController.addJavaScriptHandler(
                    handlerName: 'pdfExport',
                    callback: (args) async {
                      if (args.isNotEmpty) {
                        await _generatePdfFromData(args[0].toString());
                      }
                      return true;
                    },
                  );

                  _webViewController.addJavaScriptHandler(
                    handlerName: 'downloadFile',
                    callback: (args) async {
                      if (args.isNotEmpty) {
                        String url = args[0].toString();
                        String filename = url.split('/').last;
                        await _handleDownload(url, filename);
                      }
                      return true;
                    },
                  );

                  // Inject JavaScript to intercept download links and Excel/PDF buttons
                  _webViewController.evaluateJavascript(source: '''
                    // Remove any existing listeners to avoid duplicates
                    if (window.downloadListenerAdded) {
                      return;
                    }
                    window.downloadListenerAdded = true;
                    
                    // Intercept Excel button clicks
                    function interceptExcelButton() {
                      const excelButton = document.querySelector('button[data-export="excel"], a[data-export="excel"], button.excel-export, a.excel-export');
                      if (excelButton) {
                        excelButton.onclick = function(e) {
                          e.preventDefault();
                          try {
                              const table = document.querySelector('.product-table');
                              if (!table) {
                                  console.error('Table not found');
                                  return;
                              }
                              
                              // Extract table data
                              const rows = Array.from(table.querySelectorAll('tr'));
                              const data = rows.map(row => {
                                  return Array.from(row.querySelectorAll('th, td')).map(cell => cell.textContent.trim());
                              });
                              
                              // Send data to Flutter
                              window.flutter_inappwebview.callHandler('excelExport', JSON.stringify(data));
                          } catch (error) {
                              console.error('Excel export error:', error);
                              alert('Error exporting to Excel: ' + error.message);
                          }
                        };
                      }
                    }
                    
                    // Intercept PDF button clicks
                    function interceptPdfButton() {
                      const pdfButton = document.querySelector('button[data-export="pdf"], a[data-export="pdf"], button.pdf-export, a.pdf-export');
                      if (pdfButton) {
                        pdfButton.onclick = function(e) {
                          e.preventDefault();
                          try {
                              console.log('PDF button clicked');
                              
                              // Extract data from tables
                              const purchaserTable = document.querySelector('.col-6:first-child table');
                              const supplierTable = document.querySelector('.col-6:last-child table');
                              const productTable = document.querySelector('.product-table');
                              
                              const reportData = {};
                              
                              // Extract purchaser details
                              if (purchaserTable) {
                                  reportData.purchaser = {};
                                  const rows = purchaserTable.querySelectorAll('tr');
                                  rows.forEach(row => {
                                      const cells = row.querySelectorAll('td');
                                      if (cells.length >= 3) {
                                          const label = cells[0].textContent.trim();
                                          const value = cells[2].textContent.trim();
                                          reportData.purchaser[label] = value;
                                      }
                                  });
                              }
                              
                              // Extract supplier details
                              if (supplierTable) {
                                  reportData.supplier = {};
                                  const rows = supplierTable.querySelectorAll('tr');
                                  rows.forEach(row => {
                                      const cells = row.querySelectorAll('td');
                                      if (cells.length >= 3) {
                                          const label = cells[0].textContent.trim();
                                          const value = cells[2].textContent.trim();
                                          reportData.supplier[label] = value;
                                      }
                                  });
                              }
                              
                              // Extract product table data
                              if (productTable) {
                                  reportData.products = [];
                                  
                                  // Get headers
                                  const headers = [];
                                  const headerCells = productTable.querySelectorAll('thead th');
                                  headerCells.forEach(cell => {
                                      headers.push(cell.textContent.trim());
                                  });
                                  reportData.products.push(headers);
                                  
                                  // Get data rows
                                  const bodyRows = productTable.querySelectorAll('tbody tr');
                                  bodyRows.forEach(row => {
                                      const rowData = [];
                                      const cells = row.querySelectorAll('td');
                                      cells.forEach(cell => {
                                          rowData.push(cell.textContent.trim());
                                      });
                                      if (rowData.length > 0) {
                                          reportData.products.push(rowData);
                                      }
                                  });
                              }
                              
                              // Send data to Flutter
                              window.flutter_inappwebview.callHandler('pdfExport', JSON.stringify(reportData));
                          } catch (error) {
                              console.error('PDF generation error:', error);
                              alert('Error generating PDF: ' + error.message);
                          }
                        };
                      }
                    }
                    
                    // Call immediately and also set up a MutationObserver to handle dynamically added buttons
                    interceptExcelButton();
                    interceptPdfButton();
                    const observer = new MutationObserver(function(mutations) {
                      interceptExcelButton();
                      interceptPdfButton();
                    });
                    observer.observe(document.body, { childList: true, subtree: true });
                    
                    document.addEventListener('click', function(e) {
                      if (e.target.tagName === 'A' && e.target.href) {
                        // Check if it's a download link (customize this logic based on your needs)
                        if (e.target.download || 
                            e.target.href.includes('/download/') ||
                            e.target.href.includes('.pdf') ||
                            e.target.href.includes('.doc') ||
                            e.target.href.includes('.xls') ||
                            e.target.href.includes('.zip') ||
                            e.target.href.includes('.jpg') ||
                            e.target.href.includes('.png') ||
                            e.target.getAttribute('target') === '_blank') {
                          e.preventDefault();
                          window.flutter_inappwebview.callHandler('downloadFile', e.target.href);
                        }
                      }
                    });
                    
                    // Also handle forms that might trigger downloads
                    document.addEventListener('submit', function(e) {
                      if (e.target.action && (
                          e.target.action.includes('/download/') ||
                          e.target.action.includes('export') ||
                          e.target.action.includes('report'))) {
                        // Let form submit naturally but also try to handle as download
                        setTimeout(function() {
                          if (e.target.action) {
                            window.flutter_inappwebview.callHandler('downloadFile', e.target.action);
                          }
                        }, 1000);
                      }
                    });
                  ''');

                  _webViewController
                      .evaluateJavascript(
                          source: "sessionStorage.getItem('username');")
                      .then((value) {
                    setState(() {
                      _username = value?.replaceAll('"', '');
                    });
                    if (_username != null && _usercreated == false) {
                      _updateUsername(_username!);
                    }
                  });

                  _webViewController
                      .evaluateJavascript(
                          source: "sessionStorage.getItem('password');")
                      .then((value) {
                    setState(() {
                      _password = value?.replaceAll('"', '');
                    });
                  });
                },
                onLoadError: (controller, url, code, message) {
                  print(
                      'Load error - URL: $url, Code: $code, Message: $message');

                  final lowerMessage = message.toLowerCase();

                  if (code == -2 ||
                      lowerMessage.contains('err_internet_disconnected') ||
                      lowerMessage.contains('err_name_not_resolved') ||
                      lowerMessage.contains('err_network_changed') ||
                      lowerMessage.contains('err_connection_timed_out') ||
                      lowerMessage.contains('err_connection_closed') ||
                      lowerMessage.contains('err_connection_refused')) {
                    _setNoInternetError();
                    return;
                  }

                  // Handle ERR_CACHE_MISS error
                  if (message.contains('ERR_CACHE_MISS') ||
                      message.contains('net::ERR_CACHE_MISS') ||
                      code == -400) {
                    print('Cache miss error detected');

                    setState(() {
                      _isLoading = false;
                    });

                    // Load the home page or the last known good URL
                    Future.delayed(Duration(milliseconds: 100), () {
                      if (_navigationHistory.length > 1) {
                        // Go to the previous page in our tracked history
                        final previousUrl =
                            _navigationHistory[_navigationHistory.length - 2];
                        print('Reloading previous URL: $previousUrl');
                        controller.loadUrl(
                            urlRequest: URLRequest(url: WebUri(previousUrl)));
                      } else {
                        // Fallback to home page
                        print('Loading home page after cache miss');
                        controller.loadUrl(
                            urlRequest: URLRequest(
                                url: WebUri(
                                    'https://mepgrouperp.com/sss/sec_mobile_app/main/home.php')));
                      }
                    });
                  }
                },
                onLoadHttpError: (controller, url, statusCode, description) {
                  print(
                      'HTTP Error - URL: $url, Status: $statusCode, Description: $description');
                  setState(() {
                    _isLoading = false;
                  });
                },
                onReceivedError: (controller, request, error) {
                  final description = error.description.toLowerCase();
                  final typeStr = error.type.toString().toLowerCase();

                  if (description.contains('err_internet_disconnected') ||
                      description.contains('err_name_not_resolved') ||
                      description.contains('err_network_changed') ||
                      description.contains('err_connection_timed_out') ||
                      description.contains('err_connection_closed') ||
                      description.contains('err_connection_refused') ||
                      typeStr.contains('host_lookup') ||
                      typeStr.contains('connect') ||
                      typeStr.contains('timeout')) {
                    _setNoInternetError();
                  }

                  print(
                      'Received error - URL: ${request.url}, Type: ${error.type}, Description: ${error.description}');
                },
                onProgressChanged: (controller, progress) {
                  // Optional: You can use this to show progress
                  // print('Progress: $progress%');
                },
              ),
            if (_isLoading && !_noInternetError)
              const Center(
                child: CircularProgressIndicator(),
              ),
            if (_noInternetError)
              Center(
                child: Container(
                  decoration: BoxDecoration(),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Image.asset(
                        'assets/netbg.png',
                        fit: BoxFit.contain,
                        width: 1000.0,
                        height: 250.0,
                      ),
                      const Text(
                        'No internet connection',
                        style: TextStyle(
                            fontSize: 22.0,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFFFF5508)),
                      ),
                      const Text(
                        'Check Your Connection or',
                        style: TextStyle(
                            fontSize: 16.0,
                            fontWeight: FontWeight.w500,
                            color: Color.fromARGB(255, 150, 145, 143)),
                      ),
                      const SizedBox(height: 16.0),
                      ElevatedButton(
                        onPressed: () {
                          _reloadWebView();
                        },
                        child: const Text('Try Again'),
                      ),
                      const SizedBox(height: 12.0),
                      ElevatedButton(
                        onPressed: () {
                          Navigator.pushNamed(context, '/login');
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0069b5),
                          foregroundColor: Colors.white,
                        ),
                        child: const Text('Go to Offline Mode'),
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

  // Helper method to get file extension from MIME type
  String _getExtensionFromMimeType(String mimeType) {
    switch (mimeType.toLowerCase()) {
      case 'application/pdf':
        return '.pdf';
      case 'image/jpeg':
        return '.jpg';
      case 'image/png':
        return '.png';
      case 'application/vnd.ms-excel':
        return '.xls';
      case 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet':
        return '.xlsx';
      case 'application/msword':
        return '.doc';
      case 'application/vnd.openxmlformats-officedocument.wordprocessingml.document':
        return '.docx';
      case 'text/plain':
        return '.txt';
      case 'application/zip':
        return '.zip';
      default:
        return '.file';
    }
  }

  void _setNoInternetError() {
    if (_noInternetError) {
      return;
    }

    setState(() {
      _noInternetError = true;
      _isLoading = false;
    });
  }

  void _reloadWebView() {
    setState(() {
      _noInternetError = false;
    });

    _webViewController.reload();
  }

  Future<void> _requestPermissions() async {
    var locationStatus = await perm.Permission.location.request();
    var cameraStatus = await perm.Permission.camera.request();
    var storageStatus = await perm.Permission.storage.request();

    if (locationStatus == perm.PermissionStatus.granted) {
      print('Location permission granted');
    } else {
      print('Location permission denied');
      // Show dialog and close app if location is denied
      _showLocationDisabledDialog();
    }

    if (cameraStatus == perm.PermissionStatus.granted) {
      print('Camera permission granted');
    } else {
      print('Camera permission denied');
    }

    if (storageStatus == perm.PermissionStatus.granted) {
      print('Storage permission granted');
    } else {
      print('Storage permission denied');
    }
  }

  // UPDATED: More reliable location check with better error handling
  void _startLocationPermissionCheck() {
    print('🔍 Starting location permission check timer');

    // Initial check immediately
    _checkLocationStatus();

    // Then check every 5 seconds
    _locationPermissionTimer =
        Timer.periodic(const Duration(seconds: 5), (timer) async {
      print('⏰ Timer tick - checking location (${DateTime.now()})');

      try {
        // Method 1: Check if location service is enabled using Geolocator
        bool serviceEnabled = await Geolocator.isLocationServiceEnabled();

        print('📍 Location service enabled: $serviceEnabled');

        if (!serviceEnabled) {
          print('❌ Location service is DISABLED - Closing app');
          timer.cancel();
          _showLocationDisabledDialog();
          return;
        }

        // Method 2: Check permission status using Geolocator
        LocationPermission permission = await Geolocator.checkPermission();
        print('🔐 Location permission: $permission');

        if (permission == LocationPermission.denied ||
            permission == LocationPermission.deniedForever) {
          print('❌ Location permission DENIED - Closing app');
          timer.cancel();
          _showLocationDisabledDialog();
          return;
        }

        // Optional: Also check using permission_handler package
        var permStatus = await perm.Permission.location.status;
        print('🔓 Permission handler status: $permStatus');

        if (permStatus.isDenied || permStatus.isPermanentlyDenied) {
          print('❌ Permission handler says DENIED - Closing app');
          timer.cancel();
          _showLocationDisabledDialog();
        }
      } catch (e) {
        print('⚠️ Error in location check: $e');
      }
    });
  }
}
