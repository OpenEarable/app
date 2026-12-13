import 'package:cupertino_native_better/cupertino_native_better.dart'
    show CNSegmentedControl;
import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoSlidingSegmentedControl;
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:open_earable_flutter/open_earable_flutter.dart';
import 'package:open_wearable/widgets/common/app_navigation_bar.dart';
import 'package:open_wearable/widgets/common/app_toolbar_button.dart';
import 'package:open_wearable/view_models/sensor_data_provider.dart';
import 'package:open_wearable/view_models/wearables_provider.dart';
import 'package:open_wearable/widgets/common/no_devices_prompt.dart';
import 'package:open_wearable/widgets/connector_activity_indicator.dart';
import 'package:open_wearable/widgets/recording_activity_indicator.dart';
import 'package:open_wearable/widgets/sensors/configuration/sensor_configuration_view.dart';
import 'package:open_wearable/widgets/sensors/local_recorder/local_recorder_view.dart';
import 'package:open_wearable/widgets/sensors/values/sensor_values_page.dart';
import 'package:provider/provider.dart';

class SensorPageController {
  _SensorPageState? _state;
  int? _pendingTabIndex;

  void _attach(_SensorPageState state) {
    _state = state;
    if (_pendingTabIndex != null) {
      state.openTab(_pendingTabIndex!);
      _pendingTabIndex = null;
    }
  }

  void _detach(_SensorPageState state) {
    if (_state == state) {
      _state = null;
    }
  }

  void openTab(int tabIndex) {
    final attachedState = _state;
    if (attachedState == null) {
      _pendingTabIndex = tabIndex;
      return;
    }
    attachedState.openTab(tabIndex);
  }
}

class SensorPage extends StatefulWidget {
  final SensorPageController? controller;

  const SensorPage({
    super.key,
    this.controller,
  });

  @override
  State<SensorPage> createState() => _SensorPageState();
}

class _SensorPageState extends State<SensorPage>
    with SingleTickerProviderStateMixin {
  static const _configureLabel = 'Configure';
  static const _liveDataLabel = 'Live Data';
  static const _recorderTabLabel = 'Recorder';
  static const _tabLabels = [_configureLabel, _liveDataLabel, _recorderTabLabel];

  late final TabController _tabController;
  final Map<(Wearable, Sensor), SensorDataProvider> _sensorDataProviders = {};
  WearablesProvider? _wearablesProvider;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    widget.controller?._attach(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final wearablesProvider = context.read<WearablesProvider>();
    if (_wearablesProvider == wearablesProvider) {
      return;
    }
    _wearablesProvider?.removeListener(_syncSensorDataProviders);
    _wearablesProvider = wearablesProvider;
    _wearablesProvider?.addListener(_syncSensorDataProviders);
    _syncSensorDataProviders();
  }

  @override
  void didUpdateWidget(covariant SensorPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?._detach(this);
      widget.controller?._attach(this);
    }
  }

  @override
  void dispose() {
    _wearablesProvider?.removeListener(_syncSensorDataProviders);
    for (final provider in _sensorDataProviders.values) {
      provider.dispose();
    }
    _sensorDataProviders.clear();
    widget.controller?._detach(this);
    _tabController.dispose();
    super.dispose();
  }

  void openTab(int tabIndex) {
    final safeIndex = tabIndex.clamp(0, _tabController.length - 1).toInt();
    if (_tabController.index == safeIndex) return;
    _tabController.animateTo(safeIndex);
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<WearablesProvider>(
      builder: (context, wearablesProvider, child) {
        final hasConnectedDevices = wearablesProvider.wearables.isNotEmpty;
        final noDevicesPrompt = Center(
          child: NoDevicesPrompt(
            onScanPressed: () => context.push('/connect-devices'),
          ),
        );

        return Scaffold(
          body: NestedScrollView(
            headerSliverBuilder:
                (BuildContext context, bool innerBoxIsScrolled) {
              return [
                AppNavigationBar(
                  title: const Text("Sensors"),
                  actions: [
                    const AppBarRecordingIndicator(),
                    const ConnectorActivityIndicator(),
                    AppToolbarButton(
                      label: 'Connect devices',
                      icon: Icons.bluetooth,
                      onPressed: () {
                        context.push('/connect-devices');
                      },
                    ),
                  ],
                ).buildSliver(
                  context,
                  scrolledUnder: innerBoxIsScrolled,
                  bottom: _buildTabSelector(context),
                ),
              ];
            },
            body: TabBarView(
              controller: _tabController,
              children: [
                hasConnectedDevices
                    ? SensorConfigurationView(
                        onSetConfigPressed: () {
                          _tabController.animateTo(1);
                        },
                      )
                    : noDevicesPrompt,
                hasConnectedDevices
                    ? SensorValuesPage(
                        sharedProviders: _sensorDataProviders,
                      )
                    : noDevicesPrompt,
                const LocalRecorderView(),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Keeps the Apple segmented control in sync with taps and page swipes.
  PreferredSizeWidget _buildTabSelector(BuildContext context) {
    if (Theme.of(context).platform == TargetPlatform.macOS) {
      return _buildMacSelector();
    }
    if (!AppNavigationBar.usesCupertino(context)) {
      return TabBar(
        controller: _tabController,
        tabs: [
          const Tab(text: _configureLabel),
          const Tab(text: _liveDataLabel),
          Tab(child: _recorderLabel()),
        ],
      );
    }

    return PreferredSize(
      preferredSize: const Size.fromHeight(48),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: SizedBox(
          height: 48,
          child: ListenableBuilder(
            listenable: _tabController,
            builder: (context, _) => Row(
              children: [
                Expanded(
                  child: CNSegmentedControl(
                    labels: _tabLabels,
                    height: 44,
                    selectedIndex: _tabController.index,
                    onValueChanged: openTab,
                    semanticLabel: 'Sensors',
                  ),
                ),
                const RecordingActivityIndicator(size: 14),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Centers the Mac view selector using the standard Cupertino appearance.
  //TODO: move this to the same logic as iOS
  PreferredSizeWidget _buildMacSelector() => PreferredSize(
        preferredSize: const Size.fromHeight(48),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Center(
            child: SizedBox(
              width: 384,
              child: ListenableBuilder(
                listenable: _tabController,
                builder: (context, _) => CupertinoSlidingSegmentedControl<int>(
                  groupValue: _tabController.index,
                  onValueChanged: (index) {
                    if (index != null) openTab(index);
                  },
                  children: {
                    0: const Text(_configureLabel),
                    1: const Text(_liveDataLabel),
                    2: _recorderLabel(),
                  },
                ),
              ),
            ),
          ),
        ),
      );

  /// Pairs the recording status dot with its tab label.
  Widget _recorderLabel() => const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          RecordingActivityIndicator(size: 14),
          SizedBox(width: 4),
          Flexible(child: Text(_recorderTabLabel, overflow: TextOverflow.ellipsis)),
        ],
      );

  void _syncSensorDataProviders() {
    final wearables = _wearablesProvider?.wearables ?? const <Wearable>[];
    for (final wearable in wearables) {
      if (!wearable.hasCapability<SensorManager>()) {
        continue;
      }
      for (final sensor
          in wearable.requireCapability<SensorManager>().sensors) {
        _sensorDataProviders.putIfAbsent(
          (wearable, sensor),
          () => SensorDataProvider(
            wearable: wearable,
            sensor: sensor,
          ),
        );
      }
    }

    _sensorDataProviders.removeWhere((key, provider) {
      final keepProvider = wearables.any(
        (wearable) =>
            wearable.hasCapability<SensorManager>() &&
            wearable == key.$1 &&
            wearable.requireCapability<SensorManager>().sensors.contains(
                  key.$2,
                ),
      );
      if (!keepProvider) {
        provider.dispose();
      }
      return !keepProvider;
    });
  }
}
