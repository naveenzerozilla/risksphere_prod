import 'package:easy_localization/easy_localization.dart';

import '../../models/my_location_list_model.dart';
import '../../models/sov_list_model.dart';
import '../../utils/global_imports.dart';
import 'package:RiskSphere/models/role_model.dart' as roleModel;
import '../chatbot/chatbot.dart';
import '../event/event_visualisations.dart';
import '../payments/purchase_license.dart';
import '../wildfire/wildfire_screen.dart';
import '../earthquake/earthquake_screen.dart';
import '../climate/climate_screen.dart';
import 'widgets/hazard_cell.dart';

class MontoringSovList extends StatefulWidget {
  final String? status;
  final String? accountID;
  final String? subAccountID;
  final String accountName;
  final String subAccountName;
  final String? initialProcessId;
  final String? initialSubProcessId;
  final String? monitoringSovId;

  const MontoringSovList({
    super.key,
    this.status,
    this.accountID,
    this.subAccountID,
    this.accountName = '',
    this.subAccountName = '',
    this.initialProcessId,
    this.initialSubProcessId,
    this.monitoringSovId,
  });

  @override
  State<MontoringSovList> createState() => _MySovListState();
}

class _MySovListState extends State<MontoringSovList>
    with TickerProviderStateMixin {
  Timer? _refreshTimer;
  static bool _hasActiveTimer = false;
  bool _isSharingSov = false;
  bool _isExpanded = false;
  bool sovDeleteStatus = false;
  bool _showNotificationDot = true;
  TabController? _masterTabController;
  late TabController _tabController;
  String selectedProcessId = "";
  bool isSelectionMode = false;
  List<bool> selectedList = [];
  String isMaintenance = "";
  Set<int> expandedIndexes = {};
  bool isHasAnyPlan = false;
  String? trialMap;
  TextEditingController mobileController = TextEditingController();
  String selectedDropdown = 'TPV';
  int? touchedIndex;
  GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  int requestActionIndex = 0;
  List<roleModel.Roles> filterRoleList = [];
  List<roleModel.Roles> filterRoles = [];
  List<String> filterNames = [];
  List<String> filterEmails = [];
  List<String> filterPhones = [];
  List<String> filterCompanies = [];
  List<String> filterStatus = [];
  roleModel.Roles? selectedRoleForFilter;
  String selectedStatus = '';
  String locationQuery = '';
  bool showSelectAll = false;
  bool isAllSelected = false;
  bool isPgAdmin = false;
  bool isAdmin = false;
  bool isSuperAdmin = false;
  bool isIndivudual = false;
  ScrollController _scrollController1 = ScrollController();
  Timer? deBouncer;
  List<MyLocation> selectedLocations = [];
  File? files;
  TabController? _mainTabController;
  int selectedMainTab = 0;
  int selectedTab = 0;
  int selectedMasterTab = 0;
  Set<String> selectedSovIds = {};

  String _sovQuery = "";
  bool showCheckbox = false;
  bool showNonCorporateManagementTab = true;
  bool showCorporateManagementTab = true;
  bool showEmployeeManagementTab = true;
  bool showCorporateList = true;
  bool showCorporateUserListDropdown = true;
  bool showCorporateVerificationTab = true;
  bool showCorporateProfile = true;
  bool addToSOVCheck = false;
  bool isLoading = false;
  var conflictLocations;
  bool hasAnyPlan = false;
  String? hasLicenseStatus = "1";
  String? hasGeocodingStatus = "1";
  String? hasHazardLicenseStatus = "1";
  List<TargetFocus> targets = [];

  String selectedSovId = "";
  TextEditingController sovController = TextEditingController();
  TextEditingController tagController = TextEditingController();

  bool isUploadInProgress = false;

  void debounce(VoidCallback callback,
      {Duration duration = const Duration(seconds: 1)}) {
    if (deBouncer != null) {
      deBouncer!.cancel();
    }
    deBouncer = Timer(duration, callback);
  }

  bool isProcessing = false;

  bool _isDisposed = false;

// State fields
  final _processIndex$ = BehaviorSubject<int>.seeded(0);

  @override
  void initState() {
    super.initState();

    _setClaims();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = context.read<SOVListProvider>();

      provider.fetchMonitoringSovList(
        context,
        _sovQuery,
        widget.status,
        widget.monitoringSovId,
        isRefresh: true,
        pageSize: 20,
      );
    });

    _scrollController1.addListener(_onMonitoringScroll);
  }

  void _onMonitoringScroll() {
    if (!_scrollController1.hasClients) return;

    final provider = context.read<SOVListProvider>();

    final maxScroll = _scrollController1.position.maxScrollExtent;
    final currentScroll = _scrollController1.position.pixels;
    final extentAfter = _scrollController1.position.extentAfter;

    if ((extentAfter < 500 ||
            currentScroll >= maxScroll - 400 ||
            (maxScroll > 0 && currentScroll >= maxScroll * 0.70)) &&
        !provider.isNextPageLoading &&
        !provider.isLoading &&
        (provider.monitoringNextPageExists || provider.nextPageExists)) {
      provider.fetchMonitoringSovList(
        context,
        _sovQuery,
        widget.status,
        widget.monitoringSovId,
        pageSize: 20,
        eventType: selectedEventType == 'All' ? null : selectedEventType,
      );
    }
  }

  MyLocationListProvider? _myLocationProvider;

  @override
  void dispose() {
    _scrollController1.removeListener(_onMonitoringScroll);
    _scrollController1.dispose();
    _processIndex$.close();
    _refreshTimer?.cancel();
    _refreshTimer?.cancel();
    _isDisposed = true;
    _mainTabController?.dispose();
    _masterTabController?.dispose();
    _tabController.dispose();
    _refreshTimer?.cancel();
    _hasActiveTimer = false;
    _isDisposed = true;

    _myLocationProvider?.clearAllFilters();
    _myLocationProvider?.clearSelection();
    _myLocationProvider?.clearRatingsFilter();
    _myLocationProvider?.myLocationList.clear();
    _myLocationProvider?.certifiedLocationList.clear();
    _myLocationProvider?.selectedLocations.clear();
    _myLocationProvider?.summaryList.clear();

    super.dispose();
  }

  void _setClaims() async {
    final adminValues = await Future.wait([
      SharedPreferenceService.getClaimForSubfeature(
          SharedPreferenceService.IS_PG_ADMIN),
      SharedPreferenceService.getClaimForSubfeature(
          SharedPreferenceService.IS_ADMIN),
      SharedPreferenceService.getClaimForSubfeature(
          SharedPreferenceService.IS_SUPER_ADMIN),
      SharedPreferenceService.getClaimForSubfeature(
          SharedPreferenceService.Is_Indivudual),
      SharedPreferenceService.getHasAnyPlan(),
    ]);

    isPgAdmin = adminValues[0] ?? false;
    isAdmin = adminValues[1] ?? false;
    isSuperAdmin = adminValues[2] ?? false;
    isHasAnyPlan = adminValues[4] ?? false;
    isHasAnyPlan = adminValues[4] ?? false;

    trialMap = await SharedPreferenceService.getTrialPeriodStartRaw();
    if (mounted) setState(() {});
  }

  String selectedSov = 'my';
  String selectedEventType = 'All';

  final List<String> eventTypes = [
    'All',
    'Earthquake',
    'Hurricane',
    'Wildfire',
    'Climate',
  ];

  Color _getEventTypeColor(String type) {
    switch (type.toLowerCase()) {
      case 'wildfire':
        return const Color(0xFFFF5722);
      case 'earthquake':
        return const Color(0xFFF59E0B);
      case 'hurricane':
        return const Color(0xFF26C6DA);
      case 'climate':
        return const Color(0xFF4CAF50);
      default:
        return const Color(0xFF2196F3);
    }
  }

  IconData _getEventTypeIcon(String type) {
    switch (type.toLowerCase()) {
      case 'wildfire':
        return Icons.local_fire_department_outlined;
      case 'earthquake':
        return Icons.speed;
      case 'hurricane':
        return Icons.cyclone;
      case 'climate':
        return Icons.cloud_outlined;
      default:
        return Icons.layers_rounded;
    }
  }

  Future<void> _onSelectEventType(String type) async {
    if (selectedEventType == type) return;

    setState(() {
      selectedEventType = type;
    });

    final provider = context.read<SOVListProvider>();

    await provider.fetchMonitoringSovList(
      context,
      _sovQuery,
      widget.status,
      widget.monitoringSovId,
      isRefresh: true,
      pageSize: 20,
      eventType: type == 'All' ? null : type,
    );
  }

  Widget _buildEventTypeFAB(
      ThemeProvider themeProvider, CustomTypography typography) {
    return Container(
      margin: const EdgeInsets.only(bottom: 1.0),
      child: SpeedDial(
        animatedIcon: AnimatedIcons.menu_close,
        animatedIconTheme: const IconThemeData(size: 22.0),
        backgroundColor: AppColors.primaryMain,
        foregroundColor: themeProvider.getTheme.colorScheme.onPrimary,
        children: [
          SpeedDialChild(
            child: const Icon(Icons.cloud_outlined),
            backgroundColor: AppColors.primaryMain,
            foregroundColor: themeProvider.getTheme.colorScheme.onPrimary,
            label: 'Climate',
            labelStyle: typography.Body1,
            onTap: () => _onSelectEventType('Climate'),
          ),
          SpeedDialChild(
            child: const Icon(Icons.local_fire_department_rounded),
            backgroundColor: AppColors.primaryMain,
            foregroundColor: themeProvider.getTheme.colorScheme.onPrimary,
            label: 'Wildfire',
            labelStyle: typography.Body1,
            onTap: () => _onSelectEventType('Wildfire'),
          ),
          SpeedDialChild(
            child: const Icon(Icons.cyclone),
            backgroundColor: AppColors.primaryMain,
            foregroundColor: themeProvider.getTheme.colorScheme.onPrimary,
            label: 'Hurricane',
            labelStyle: typography.Body1,
            onTap: () => _onSelectEventType('Hurricane'),
          ),
          SpeedDialChild(
            child: const Icon(Icons.speed),
            backgroundColor: AppColors.primaryMain,
            foregroundColor: themeProvider.getTheme.colorScheme.onPrimary,
            label: 'Earthquake',
            labelStyle: typography.Body1,
            onTap: () => _onSelectEventType('Earthquake'),
          ),
          SpeedDialChild(
            child: const Icon(Icons.layers_rounded),
            backgroundColor: AppColors.primaryMain,
            foregroundColor: themeProvider.getTheme.colorScheme.onPrimary,
            label: 'All',
            labelStyle: typography.Body1,
            onTap: () => _onSelectEventType('All'),
          ),
        ],
      ),
    );
  }

  Widget _buildActiveFilterHeader() {
    if (selectedEventType == 'All') {
      return const SizedBox.shrink();
    }
    final color = _getEventTypeColor(selectedEventType);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Text(
                'Filter: ',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.6),
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: color.withValues(alpha: 0.4)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      selectedEventType,
                      style: TextStyle(
                        color: color,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(width: 6),
                    GestureDetector(
                      onTap: () => _onSelectEventType('All'),
                      child: Icon(
                        Icons.close,
                        size: 14,
                        color: color,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          GestureDetector(
            onTap: () => _onSelectEventType('All'),
            child: const Text(
              'Clear Filter',
              style: TextStyle(
                color: AppColors.primaryMain,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context1) {
    var typography = CustomTypography(context);
    return SafeArea(
      child: PopScope(
        onPopInvokedWithResult: (canPop, result) {
          Provider.of<MyLocationListProvider>(context, listen: false)
              .clearSelection();
        },
        child: Consumer<UserProfileProvider>(
          builder: (context, userProfileProvider, child) {
            return Consumer2<ThemeProvider, MyLocationListProvider>(
              builder: (
                context,
                themeProvider,
                locationProfileProvider,
                child,
              ) {
                return Scaffold(
                  key: _scaffoldKey,
                  backgroundColor: const Color(0xFF121212),
                  appBar: CustomAppBar(
                    hasAnyPlan: hasAnyPlan,
                    isExpanded: _isExpanded,
                    showNotificationDot: _showNotificationDot,
                    onExpandPressed: (isExpanded) {
                      setState(() {
                        _isExpanded = isExpanded;
                      });
                    },
                    onSearchPressed: () {
                      setState(() {
                        _isExpanded = !_isExpanded;
                      });
                    },
                  ),
                  floatingActionButton:
                      _buildEventTypeFAB(themeProvider, typography),
                  drawer: CustomDrawer(),
                  bottomNavigationBar: const CustomBottomNavBar(),
                  body: Stack(
                    children: [
                      Column(
                        mainAxisAlignment: MainAxisAlignment.start,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                              padding: const EdgeInsets.only(left: 20),
                              child: const Text(
                                "Monitoring SoV",
                                style: TextStyle(
                                    fontSize: 18,
                                    color: Colors.white,
                                    fontWeight: FontWeight.w400),
                              )),
                          SizedBox(height: CustomSpacing.one),
                          Container(
                              padding: const EdgeInsets.only(left: 20),
                              child: const Text(
                                "Create focused monitoring groups for live natural catastrophe tracking. Maximum 5 SoVs, up to 15 locations each.",
                                style: TextStyle(
                                    fontSize: 13,
                                    color: Color.fromRGBO(255, 255, 255, 0.7),
                                    fontWeight: FontWeight.w400),
                              )),
                          Expanded(
                            child: Container(
                              margin: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 1),
                              child: monitoringsovBody(typography),
                            ),
                          ),
                        ],
                      ),
                      Positioned(
                        bottom: 80,
                        right: 16,
                        child: GestureDetector(
                          onTap: () {
                            showModalBottomSheet(
                              context: context,
                              isScrollControlled: true,
                              useSafeArea: true,
                              backgroundColor: Colors.transparent,
                              builder: (_) => ChatbotBottomSheet(
                                page: "monitoringsov",
                                monitoringSovId: widget.monitoringSovId,
                                eventType: selectedEventType == 'All'
                                    ? ''
                                    : selectedEventType,
                                locationId: locationProfileProvider
                                    .locationProfile?.finalAddress?.locationId
                                    .toString(),
                              ),
                            );
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 5),
                            decoration: BoxDecoration(
                              color: Colors.black87,
                              borderRadius: BorderRadius.circular(25),
                              boxShadow: const [
                                BoxShadow(
                                  color: Colors.black26,
                                  blurRadius: 6,
                                ),
                              ],
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Text(
                                  "Need Help?",
                                  style: TextStyle(color: Colors.white),
                                ),
                                const SizedBox(width: 8),
                                CircleAvatar(
                                  radius: 16,
                                  backgroundColor: AppColors.primaryMain,
                                  child: const Icon(Icons.smart_toy,
                                      color: Colors.white, size: 18),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }

  String safeParseInt(dynamic value) {
    if (value == null) return "0";
    try {
      int parsed = int.parse(value.toString());
      return parsed.toString();
    } catch (e) {
      return "0";
    }
  }

  bool get _showHazardColumn => true;

  Widget monitoringsovBody(CustomTypography typography) {
    return Consumer2<SOVListProvider, UserProfileProvider>(
        builder: (context, sovListProvider, user, _) {
      final String trialStatus = user.trialInfo['status'] ?? '';

      return (trialStatus.contains('Expired') && isHasAnyPlan == false)
          ? Container(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface.withOpacity(0.95),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(height: 10),
                  Padding(
                    padding: const EdgeInsets.all(8.0),
                    child: MessageCard(
                      messageTextSpans: [
                        TextSpan(
                          text:
                              'We hope you\'ve enjoyed your trial period! To continue accessing your account and keep your data safe, please upgrade before ${trialMap ?? 'your trial end date'}. After this date, we will need to delete your data. Thank you for being with us!',
                          style: typography.Body1,
                        ),
                        TextSpan(
                          text: ' Upgrade Now!',
                          style: typography.Body1.copyWith(
                            color: AppColors.primaryMain,
                          ),
                          recognizer: TapGestureRecognizer()
                            ..onTap = () {
                              Navigator.of(context).push(MaterialPageRoute(
                                  builder: (_) => PurchaseLicensePage()));
                            },
                        ),
                      ],
                      isError: true,
                    ),
                  ),
                ],
              ),
            )
          : RefreshIndicator(
              color: AppColors.primaryMain,
              backgroundColor: const Color(0xFF2B2B2B),
              onRefresh: () async {
                final provider = context.read<SOVListProvider>();
                await provider.fetchMonitoringSovList(
                  context,
                  _sovQuery,
                  widget.status,
                  widget.monitoringSovId,
                  isRefresh: true,
                  pageSize: 20,
                  eventType:
                      selectedEventType == 'All' ? null : selectedEventType,
                );
              },
              child: NotificationListener<ScrollNotification>(
                onNotification: (ScrollNotification scrollInfo) {
                  final extentAfter = scrollInfo.metrics.extentAfter;
                  final maxScroll = scrollInfo.metrics.maxScrollExtent;
                  final currentScroll = scrollInfo.metrics.pixels;

                  if ((extentAfter < 500 ||
                          currentScroll >= maxScroll - 400 ||
                          (maxScroll > 0 &&
                              currentScroll >= maxScroll * 0.70)) &&
                      (scrollInfo is ScrollUpdateNotification ||
                          scrollInfo is ScrollEndNotification)) {
                    final provider = context.read<SOVListProvider>();
                    if (!provider.isNextPageLoading &&
                        !provider.isLoading &&
                        (provider.monitoringNextPageExists ||
                            provider.nextPageExists)) {
                      provider.fetchMonitoringSovList(
                        context,
                        _sovQuery,
                        widget.status,
                        widget.monitoringSovId,
                        pageSize: 20,
                        eventType: selectedEventType == 'All'
                            ? null
                            : selectedEventType,
                      );
                    }
                  }
                  return false;
                },
                child: ListView(
                  controller: _scrollController1,
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: [
                    SizedBox(height: CustomSpacing.three),
                    Consumer<SOVListProvider>(
                      builder: (context, sovListProvider, _) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildMonitoringSummaryTiles(context, sovListProvider),
                            const SizedBox(height: 12),
                            _buildHazardChips(context, sovListProvider),
                          ],
                        );
                      },
                    ),
                    SizedBox(height: CustomSpacing.four),
                    _buildActiveFilterHeader(),
                    const SizedBox(height: 16),
                    Consumer<SOVListProvider>(
                      builder: (context, sovListProvider, _) {
                        if (sovListProvider.isLoading) {
                          return const Padding(
                            padding: EdgeInsets.only(top: 100),
                            child: Center(child: CircularProgressIndicator()),
                          );
                        }

                        // Client-side filter by selected event type
                        final filteredList = selectedEventType == 'All'
                            ? sovListProvider.monitoringSovList
                            : sovListProvider.monitoringSovList.where((sov) {
                                final typeLower =
                                    selectedEventType.toLowerCase();
                                final hLower =
                                    (sov.hazardName ?? '').toLowerCase();
                                final eLower =
                                    (sov.eventName ?? '').toLowerCase();
                                if (typeLower == 'earthquake') {
                                  return hLower.contains('earthquake') ||
                                      hLower.contains('quake') ||
                                      eLower.contains('earthquake') ||
                                      eLower.contains('quake');
                                }
                                if (typeLower == 'wildfire') {
                                  return hLower.contains('wildfire') ||
                                      hLower.contains('fire') ||
                                      eLower.contains('wildfire') ||
                                      eLower.contains('fire');
                                }
                                if (typeLower == 'hurricane') {
                                  return hLower.contains('hurricane') ||
                                      hLower.contains('cyclone') ||
                                      eLower.contains('hurricane');
                                }
                                if (typeLower == 'climate') {
                                  return hLower.contains('climate') ||
                                      eLower.contains('climate');
                                }
                                return hLower.contains(typeLower) ||
                                    eLower.contains(typeLower);
                              }).toList();

                        if (filteredList.isEmpty) {
                          return SizedBox(
                            height: MediaQuery.of(context).size.height * 0.5,
                            child: Center(
                              child: Text(
                                selectedEventType == 'All'
                                    ? "Looks like you don't have a sov yet."
                                    : "No $selectedEventType events found.",
                                style: const TextStyle(color: Colors.white70),
                              ),
                            ),
                          );
                        }

                        final bool hasNextPage =
                            sovListProvider.monitoringNextPageExists ||
                                sovListProvider.nextPageExists;
                        final bool showFooter =
                            sovListProvider.isNextPageLoading ||
                                hasNextPage ||
                                filteredList.length > 5;

                        final int itemCount =
                            filteredList.length + (showFooter ? 1 : 0);

                        return ListView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: itemCount,
                          itemBuilder: (context, index) {
                            // Auto trigger next page prefetch when approaching end of list
                            if (index >= filteredList.length - 3 &&
                                hasNextPage &&
                                !sovListProvider.isNextPageLoading &&
                                !sovListProvider.isLoading) {
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (!sovListProvider.isNextPageLoading &&
                                    !sovListProvider.isLoading &&
                                    (sovListProvider.monitoringNextPageExists ||
                                        sovListProvider.nextPageExists)) {
                                  sovListProvider.fetchMonitoringSovList(
                                    context,
                                    _sovQuery,
                                    widget.status,
                                    widget.monitoringSovId,
                                    pageSize: 20,
                                    eventType: selectedEventType == 'All'
                                        ? null
                                        : selectedEventType,
                                  );
                                }
                              });
                            }

                            if (index == filteredList.length) {
                              if (sovListProvider.isNextPageLoading) {
                                return const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 24),
                                  child: Center(
                                    child: SizedBox(
                                      width: 26,
                                      height: 26,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.5,
                                        color: AppColors.primaryMain,
                                      ),
                                    ),
                                  ),
                                );
                              } else if (hasNextPage) {
                                // If footer is reached and more items exist, trigger auto-fetch
                                WidgetsBinding.instance
                                    .addPostFrameCallback((_) {
                                  if (!sovListProvider.isNextPageLoading &&
                                      !sovListProvider.isLoading &&
                                      (sovListProvider
                                              .monitoringNextPageExists ||
                                          sovListProvider.nextPageExists)) {
                                    sovListProvider.fetchMonitoringSovList(
                                      context,
                                      _sovQuery,
                                      widget.status,
                                      widget.monitoringSovId,
                                      pageSize: 20,
                                      eventType: selectedEventType == 'All'
                                          ? null
                                          : selectedEventType,
                                    );
                                  }
                                });

                                return Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 16),
                                  child: Center(
                                    child: OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: AppColors.primaryMain,
                                        side: const BorderSide(
                                            color: AppColors.primaryMain),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(20),
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 20, vertical: 10),
                                      ),
                                      onPressed: () {
                                        sovListProvider.fetchMonitoringSovList(
                                          context,
                                          _sovQuery,
                                          widget.status,
                                          widget.monitoringSovId,
                                          pageSize: 20,
                                          eventType: selectedEventType == 'All'
                                              ? null
                                              : selectedEventType,
                                        );
                                      },
                                      icon: const Icon(
                                          Icons
                                              .keyboard_double_arrow_down_rounded,
                                          size: 18),
                                      label: const Text(
                                        "Load More Events",
                                        style: TextStyle(
                                            fontWeight: FontWeight.w600),
                                      ),
                                    ),
                                  ),
                                );
                              } else if (filteredList.length > 5) {
                                return Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 16),
                                  child: Center(
                                    child: Text(
                                      "Showing all ${filteredList.length} events",
                                      style: const TextStyle(
                                        color: Colors.white38,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w400,
                                      ),
                                    ),
                                  ),
                                );
                              } else {
                                return const SizedBox.shrink();
                              }
                            }

                            final sov = filteredList[index];

                            return GestureDetector(
                                onTap: () {
                                  final hazardLower =
                                      (sov.hazardName ?? '').toLowerCase();
                                  final eventNameLower =
                                      (sov.eventName ?? '').toLowerCase();
                                  final vendorLower =
                                      (sov.vendorName ?? '').toLowerCase();

                                  final isWildfire =
                                      hazardLower.contains('wildfire') ||
                                          hazardLower.contains('fire') ||
                                          eventNameLower.contains('wildfire') ||
                                          eventNameLower.contains('fire');

                                  final isEarthquake = hazardLower
                                          .contains('earthquake') ||
                                      hazardLower.contains('quake') ||
                                      eventNameLower.contains('earthquake') ||
                                      eventNameLower.contains('quake') ||
                                      selectedEventType.toLowerCase() ==
                                          'earthquake' ||
                                      vendorLower.contains('usgs') ||
                                      hazardLower.contains('usgs');

                                  final isClimate = hazardLower.contains('climate') ||
                                      eventNameLower.contains('climate') ||
                                      selectedEventType.toLowerCase() == 'climate';

                                  if (isWildfire) {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => WildfireScreen(
                                          initialEventId: sov.id ?? sov.eventId,
                                          initialEventName: sov.eventName,
                                        ),
                                      ),
                                    );
                                  } else if (isEarthquake) {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => EarthquakeScreen(
                                          initialEventId: sov.id ?? sov.eventId,
                                          initialEventName: sov.eventName,
                                        ),
                                      ),
                                    );
                                  } else if (isClimate) {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => ClimateScreen(
                                          initialEventId: sov.id ?? sov.eventId,
                                          initialEventName: sov.eventName,
                                        ),
                                      ),
                                    );
                                  } else {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (context) =>
                                            EventVisulisationScreen(
                                                notificationData: {
                                              'title': sov.eventName ??
                                                  "Event Details",
                                              'eventName': sov.eventName ??
                                                  "Event Details",
                                              'hazardName': sov.hazardName ??
                                                  "Event Hazard",
                                              'hazard_name': sov.hazardName ??
                                                  "Event Hazard",
                                              'body': "body",
                                              'timestamp': DateTime
                                                  .fromMillisecondsSinceEpoch(
                                                      (sov.updatedAt
                                                                  ?.iSeconds ??
                                                              sov.lastUpdateDate
                                                                  ?.iSeconds ??
                                                              0) *
                                                          1000),
                                              'eventId': sov.eventId ?? sov.id,
                                              'lat': sov.locationCoordinates
                                                  ?.latitude,
                                              'long': sov.locationCoordinates
                                                  ?.longitude,
                                              'frontendUrls': sov.frontendUrls,
                                              'otherEvents': sov.otherEvents,
                                              'other_events': sov.otherEvents
                                                  ?.map((e) => e.toJson())
                                                  .toList(),
                                              'dataSourceDate':
                                                  sov.dataSourceDate ??
                                                      sov.runDtg,
                                            }),
                                      ),
                                    );
                                  }
                                },
                                child: _buildMonitoringSovCard(
                                    sov, sovListProvider));
                          },
                        );
                      },
                    ),
                  ],
                ),
              ),
            );
    });
  }

  // Widget monitoringLimitCard() {
  //   return Container(
  //     margin: const EdgeInsets.all(6),
  //     padding: const EdgeInsets.all(8),
  //     decoration: BoxDecoration(
  //       color: const Color(0xFF1E1E1E),
  //       borderRadius: BorderRadius.circular(12),
  //       border: Border.all(
  //         color: const Color(0xFFFFA726),
  //         width: 1,
  //       ),
  //     ),
  //     child: Column(
  //       crossAxisAlignment: CrossAxisAlignment.start,
  //       children: [
  //         Row(
  //           children: [
  //             Container(
  //               padding: const EdgeInsets.all(6),
  //               decoration: BoxDecoration(
  //                 color: const Color(0xFFFFA726).withOpacity(0.15),
  //                 borderRadius: BorderRadius.circular(12),
  //               ),
  //               child: const Icon(
  //                 Icons.warning_amber_rounded,
  //                 color: Color(0xFFFFA726),
  //                 size: 22,
  //               ),
  //             ),
  //             SizedBox(width: 5),
  //             Text(
  //               "Monitoring Mode Limits Apply",
  //               style: TextStyle(
  //                 color: Color(0xFFFFA726),
  //                 fontSize: 16,
  //                 fontWeight: FontWeight.w600,
  //               ),
  //             ),
  //           ],
  //         ),
  //
  //         const SizedBox(width: 12),
  //
  //         SizedBox(height: 8),
  //
  //         // Bullet Points
  //         _BulletText(
  //           text: "Maximum 5 Monitoring SoVs allowed per workspace",
  //         ),
  //         _BulletText(
  //           text: "Maximum 15 locations per Monitoring SoV",
  //         ),
  //         _BulletText(
  //           text:
  //               "Only Monitoring-tagged SoVs can be pushed to live monitoring",
  //         ),
  //       ],
  //     ),
  //   );
  // }

  Widget _buildMonitoringSovCard(SovItem sov, SOVListProvider sOVListProvider) {
    final sovId = sov.id ?? "";
    final meta = sOVListProvider.sovMeta[sovId];
    final isRefreshPending = meta?['refresh_pending'] == true;

    final hazardLower = (sov.hazardName ?? '').toLowerCase();
    final eventNameLower = (sov.eventName ?? '').toLowerCase();
    final vendorLower = (sov.vendorName ?? '').toLowerCase();

    final isWildfire = hazardLower.contains('wildfire') ||
        hazardLower.contains('fire') ||
        eventNameLower.contains('wildfire') ||
        eventNameLower.contains('fire');

    final isEarthquake = hazardLower.contains('earthquake') ||
        hazardLower.contains('quake') ||
        eventNameLower.contains('earthquake') ||
        eventNameLower.contains('quake') ||
        vendorLower.contains('usgs') ||
        hazardLower.contains('usgs');

    final isClimate = hazardLower.contains('climate') ||
        eventNameLower.contains('climate') ||
        selectedEventType.toLowerCase() == 'climate';

    void handleCardTap() {
      if (isWildfire) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => WildfireScreen(
              initialEventId: sov.id ?? sov.eventId,
              initialEventName: sov.eventName,
            ),
          ),
        );
      } else if (isEarthquake) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => EarthquakeScreen(
              initialEventId: sov.id ?? sov.eventId,
              initialEventName: sov.eventName,
            ),
          ),
        );
      } else if (isClimate) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ClimateScreen(
              initialEventId: sov.id ?? sov.eventId,
              initialEventName: sov.eventName,
            ),
          ),
        );
      } else {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => EventVisulisationScreen(
              notificationData: {
                'title': sov.eventName ?? "Event Details",
                'eventName': sov.eventName ?? "Event Details",
                'hazardName': sov.hazardName ?? "Event Hazard",
                'hazard_name': sov.hazardName ?? "Event Hazard",
                'body': "body",
                'timestamp': sov.updatedAt?.iSeconds != null
                    ? DateTime.fromMillisecondsSinceEpoch(
                        sov.updatedAt!.iSeconds! * 1000,
                      ).toIso8601String()
                    : DateTime.now().toIso8601String(),
                'eventId': sov.id ?? sov.eventId,
                'id': sov.id ?? sov.eventId,
                'frontendUrls': sov.frontendUrls?.toJson(),
                'otherEvents': sov.otherEvents?.map((e) => e.toJson()).toList(),
              },
            ),
          ),
        );
      }
    }

    String lastUpdatedText = '—';
    if (sov.updatedAt?.iSeconds != null) {
      final dt = DateTime.fromMillisecondsSinceEpoch(
        sov.updatedAt!.iSeconds! * 1000,
      ).toUtc();
      lastUpdatedText = DateFormat('MMM d, yyyy · HH:mm').format(dt) + ' UTC';
    }

    return Opacity(
      opacity: isRefreshPending ? 0.5 : 1.0,
      child: IgnorePointer(
        ignoring: isRefreshPending,
        child: Container(
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF1C1D21), Color(0xFF24262E)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.08),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.35),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: handleCardTap,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header Row: Event Name & Hazard Cell
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                sov.eventName ?? "Event Details",
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 0.2,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  // Hazard Badge Tag
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 7, vertical: 2),
                                    decoration: BoxDecoration(
                                      color:
                                          Colors.white.withValues(alpha: 0.08),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      sov.hazardName ?? "Event",
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                  if (sov.vendorName != null &&
                                      sov.vendorName!.isNotEmpty) ...[
                                    const SizedBox(width: 6),
                                    Text(
                                      "·  ${sov.vendorName}",
                                      style: const TextStyle(
                                        color: Colors.white38,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ),
                        if (_showHazardColumn) ...[
                          const SizedBox(width: 10),
                          MonitoringHazardCell(
                            sov: sov,
                            cardBackgroundColor: const Color(0xFF1C1D21),
                            isCompact: true,
                          ),
                        ],
                      ],
                    ),

                    const SizedBox(height: 12),
                    const Divider(color: Colors.white10, height: 1),
                    const SizedBox(height: 10),

                    // Footer Row: Impacted Count, Last Updated & Navigation Arrow
                    Row(
                      children: [
                        // Impacted Pill
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: (sov.impactedLocCount ?? 0) > 0
                                ? const Color(0xFFE5484D)
                                    .withValues(alpha: 0.15)
                                : Colors.white.withValues(alpha: 0.06),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.location_on_outlined,
                                size: 13,
                                color: (sov.impactedLocCount ?? 0) > 0
                                    ? const Color(0xFFE5484D)
                                    : Colors.white54,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '${sov.impactedLocCount ?? 0} Impacted',
                                style: TextStyle(
                                  color: (sov.impactedLocCount ?? 0) > 0
                                      ? const Color(0xFFFF8588)
                                      : Colors.white70,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(width: 10),

                        // Last Updated
                        Expanded(
                          child: Row(
                            children: [
                              const Icon(
                                Icons.access_time,
                                size: 12,
                                color: Colors.white38,
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  lastUpdatedText,
                                  style: const TextStyle(
                                    color: Colors.white38,
                                    fontSize: 11,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),

                        // Arrow
                        const Icon(
                          Icons.arrow_forward_ios,
                          size: 13,
                          color: Colors.white38,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMonitoringSummaryTiles(
    BuildContext context,
    SOVListProvider sovListProvider,
  ) {
    final counts = sovListProvider.aggregationCounts;

    final totalEvents = counts?.totalNoOfEvents ??
        safeParseInt(sovListProvider.totalEvent) ??
        0;
    final totalImpacted = counts?.totalImpactedLocations ??
        safeParseInt(sovListProvider.totalImpactLocation) ??
        0;
    final totalLocs = counts?.totalLocations;

    final eventsWithHits = counts?.eventsWithHits;
    final testHits = counts?.testImpactedLocations ?? 0;

    final eventsByHazard = counts?.eventsByHazard;
    final impactedByHazard = counts?.impactedByHazard;

    return Row(
      children: [
        // Tile 1: Events
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF1C1D21), Color(0xFF24262E)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white12),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.3),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Events',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '$totalEvents',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                SplitBarWidget(data: eventsByHazard),
                const SizedBox(height: 8),
                if (eventsWithHits != null)
                  Text(
                    '$eventsWithHits of $totalEvents hit your locations',
                    style: const TextStyle(
                      color: Colors.white54,
                      fontSize: 10,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 10),
        // Tile 2: Impacted Locations
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF1C1D21), Color(0xFF24262E)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white12),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.3),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Impacted Locations',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      '$totalImpacted',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (totalLocs != null) ...[
                      const SizedBox(width: 4),
                      Text(
                        'of $totalLocs',
                        style: const TextStyle(
                          color: Colors.white54,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                SplitBarWidget(data: impactedByHazard),
                const SizedBox(height: 8),
                if (testHits > 0)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _showTestHitsExplanationDialog(context),
                    child: Text(
                      '$testHits test-site hits not counted',
                      style: const TextStyle(
                        color: Colors.white38,
                        fontSize: 10,
                        decoration: TextDecoration.underline,
                        decorationColor: Colors.white38,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  void _showTestHitsExplanationDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E2024),
        title: const Text(
          'Test-Site Hits',
          style: TextStyle(
              color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
        ),
        content: const Text(
          'Wildfire and climate are in test mode: they check a shared set of sample locations, not yours. Their rows still show those hits, but they aren\'t counted here.',
          style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK',
                style: TextStyle(color: AppColors.primaryMain)),
          ),
        ],
      ),
    );
  }

  Widget _buildHazardChips(
    BuildContext context,
    SOVListProvider sovListProvider,
  ) {
    final counts = sovListProvider.aggregationCounts;

    final totalLocs = counts?.totalLocations;
    final captionText = totalLocs != null
        ? 'Monitored locations · of $totalLocs'
        : 'Monitored locations';

    int parseVal(dynamic a, dynamic b) {
      if (a is int) return a;
      if (a != null) {
        final p = int.tryParse(a.toString());
        if (p != null) return p;
      }
      if (b is int) return b;
      if (b != null) {
        final p = int.tryParse(b.toString());
        if (p != null) return p;
      }
      return 0;
    }

    final hCount = parseVal(counts?.hurricaneMonitoringLocations,
        sovListProvider.hurricaneMonitoringLocations);
    final eCount = parseVal(counts?.earthquakeMonitoringLocations,
        sovListProvider.earthquakeMonitoringLocations);
    final wCount = parseVal(counts?.wildfireMonitoringLocations,
        sovListProvider.wildfireMonitoringLocations);
    final cCount = parseVal(counts?.climateMonitoringLocations,
        sovListProvider.climateMonitoringLocations);

    final chipItems = [
      _HazardChipData(
          hazard: 'Hurricane',
          count: hCount,
          icon: Icons.tsunami,
          color: const Color(0xFF8B93FF)),
      _HazardChipData(
          hazard: 'Earthquake',
          count: eCount,
          icon: Icons.graphic_eq,
          color: const Color(0xFFC9A27E)),
      _HazardChipData(
          hazard: 'Wildfire',
          count: wCount,
          icon: Icons.local_fire_department_outlined,
          color: const Color(0xFFF08A5D)),
      _HazardChipData(
          hazard: 'Climate',
          count: cCount,
          icon: Icons.cloud_outlined,
          color: const Color(0xFF4FC1C9)),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          captionText,
          style: const TextStyle(
            color: Colors.white54,
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: chipItems.map((item) {
            final isSelected = selectedEventType == item.hazard;
            final isAnySelected = selectedEventType != 'All';
            final opacity = isAnySelected && !isSelected ? 0.55 : 1.0;
            final isMuted = item.count == 0;

            return Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Semantics(
                  button: true,
                  selected: isSelected,
                  label: isSelected
                      ? '${item.hazard}: ${item.count} monitored. Show all events'
                      : '${item.hazard}: ${item.count} monitored. Show ${item.hazard.toLowerCase()} events',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _onSelectEventType(item.hazard),
                    child: Opacity(
                      opacity: opacity,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(
                            vertical: 8, horizontal: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E1E1E),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isSelected ? item.color : Colors.white12,
                            width: isSelected ? 1.5 : 1.0,
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              item.icon,
                              size: 18,
                              color: isMuted ? Colors.white30 : item.color,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${item.count}',
                              style: TextStyle(
                                color: isMuted ? Colors.white30 : Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              item.hazard,
                              style: TextStyle(
                                color:
                                    isMuted ? Colors.white38 : Colors.white70,
                                fontSize: 10,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }
}

class _HazardChipData {
  final String hazard;
  final int count;
  final IconData icon;
  final Color color;

  const _HazardChipData({
    required this.hazard,
    required this.count,
    required this.icon,
    required this.color,
  });
}

class SplitBarWidget extends StatelessWidget {
  final Map<String, int>? data;

  const SplitBarWidget({super.key, this.data});

  static const mapOrder = ['Hurricane', 'Earthquake', 'Wildfire', 'Climate'];
  static const mapColors = {
    'Hurricane': Color(0xFF8B93FF),
    'Earthquake': Color(0xFFC9A27E),
    'Wildfire': Color(0xFFF08A5D),
    'Climate': Color(0xFF4FC1C9),
  };

  @override
  Widget build(BuildContext context) {
    if (data == null || data!.isEmpty) {
      return Container(
        height: 5,
        decoration: BoxDecoration(
          color: Colors.white12,
          borderRadius: BorderRadius.circular(2.5),
        ),
      );
    }

    int total = 0;
    final Map<String, int> validValues = {};
    for (final key in mapOrder) {
      final val = data![key] ?? 0;
      if (val > 0) {
        validValues[key] = val;
        total += val;
      }
    }

    if (total <= 0) {
      return Container(
        height: 5,
        decoration: BoxDecoration(
          color: Colors.white12,
          borderRadius: BorderRadius.circular(2.5),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final totalWidth = constraints.maxWidth;
        final activeKeys =
            mapOrder.where((k) => (validValues[k] ?? 0) > 0).toList();
        final gapCount = activeKeys.length > 1 ? activeKeys.length - 1 : 0;
        final availableWidth = totalWidth - (gapCount * 2.0);

        final List<Widget> segments = [];

        for (int i = 0; i < activeKeys.length; i++) {
          final key = activeKeys[i];
          final val = validValues[key]!;
          double w = (val / total) * availableWidth;
          if (w < 3.0) w = 3.0;

          segments.add(
            Container(
              width: w,
              height: 5,
              decoration: BoxDecoration(
                color: mapColors[key],
                borderRadius: BorderRadius.circular(2.5),
              ),
            ),
          );

          if (i < activeKeys.length - 1) {
            segments.add(const SizedBox(width: 2));
          }
        }

        return ClipRRect(
          borderRadius: BorderRadius.circular(2.5),
          child: Row(
            children: segments,
          ),
        );
      },
    );
  }
}

Future<List<TransferAutocompleteModel>> fetchAutocompleteUsers(
    String query, String type) async {
  try {
    ApiService apiService = ApiService(AppConstant.GET_SEARCH_LIST_BY_SOV);
    String url = "/v2/search_users?search=${Uri.encodeComponent(query)}";
    var response = await apiService.get(url);
    List<TransferAutocompleteModel> users = (response['result'] as List)
        .map((user) => TransferAutocompleteModel.fromJson(user))
        .toList();

    return users;
  } catch (e) {
    print(e.toString());
    return [];
  }
}

class _AutoHideCompletedRow extends StatefulWidget {
  final int percentage;

  const _AutoHideCompletedRow({required this.percentage});

  @override
  State<_AutoHideCompletedRow> createState() => _AutoHideCompletedRowState();
}

class _AutoHideCompletedRowState extends State<_AutoHideCompletedRow> {
  bool _visible = true;

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) {
        setState(() => _visible = false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_visible) return const SizedBox.shrink();
    return Row(
      children: [
        const Icon(Icons.check_circle, color: Colors.green),
        const SizedBox(width: 8),
        Text("Completed (${widget.percentage}%)"),
      ],
    );
  }
}

class InfoCard extends StatelessWidget {
  final String title;
  final dynamic count;
  final IconData icon;
  final VoidCallback? onTap;

  const InfoCard({
    super.key,
    required this.title,
    required this.count,
    required this.icon,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    IconData displayIcon = icon;
    String displayCount = count.toString();

    if (title.contains('Impacted')) {
      displayIcon = Icons.speed;
    } else if (title.contains('Hurricane')) {
      displayIcon = Icons.description_outlined;
    } else if (title.contains('Earthquake')) {
      displayIcon = Icons.speed;
    } else if (title.contains('Wildfire')) {
      displayIcon = Icons.local_fire_department_outlined;
    } else if (title.contains('Climate')) {
      displayIcon = Icons.speed;
    } else if (title.contains('Total Events')) {
      displayIcon = Icons.description_outlined;
    }

    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 90,
        decoration: BoxDecoration(
          color: const Color(0xFF1E1E1E),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: Colors.white.withOpacity(0.08),
            width: 1.0,
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.08),
                shape: BoxShape.circle,
              ),
              child: Icon(
                displayIcon,
                color: Colors.white70,
                size: 18,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 11,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    displayCount,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String? messageError;
