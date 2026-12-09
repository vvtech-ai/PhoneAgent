import 'package:flutter/material.dart';

import '../../../../core/design/dou/dou_page_layout.dart';
import '../../../../core/design/native_page_header.dart';
import '../../../../core/design/native_notice.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/business_providers.dart';
import '../../../../app/commerce_providers.dart';
import '../widgets/clone_entry_membership_gate.dart';
import '../../../../app/clone_flow_providers.dart';
import '../../../commerce/presentation/pages/membership_route.dart';
import '../../domain/clone_creation.dart';
import '../../domain/clone_entitlement.dart';
import '../../domain/chat_clone_model.dart';
import '../../../call_models/domain/call_models.dart';
import 'clone_method_page.dart';
import 'professional_clone_route.dart';
import '../widgets/clone_creation_sheet.dart';
import '../widgets/clone_reauthentication_dialog.dart';
import '../controller/clone_creation_controller.dart';
import '../../../../core/design/native_page_background.dart';
import '../../../../core/design/native_gradient_action.dart';
import 'clone_flow_page.dart';

const _noAvailableCloneModel = '当前暂无可用的声音克隆模型';

/// Starts from the account's effective model. The model API resolves the
/// configured default when the account has no saved selection.
Future<bool> openCurrentModelClone(BuildContext context) async {
  final providers = ProviderScope.containerOf(context, listen: false);
  final owner = providers.read(loginEpochProvider);
  bool isCurrent() =>
      context.mounted &&
      ModalRoute.of(context)?.isCurrent == true &&
      owner == providers.read(loginEpochProvider);

  bool hasOwner() =>
      context.mounted && owner == providers.read(loginEpochProvider);

  final port = providers.read(cloneCreationPortProvider);
  final (CallModelCatalog, List<CloneCreationModel>) directories;
  try {
    directories = await (
      providers.read(callModelRepositoryProvider).load(),
      port.models(),
    ).wait;
  } catch (_) {
    if (context.mounted && isCurrent()) {
      showNativeNotice(context, '暂时无法读取声音克隆模型，请稍后重试');
    }
    return false;
  }
  if (!context.mounted || !isCurrent()) return false;
  final (catalog, cloneOptions) = directories;
  bool matches(CallModel model, CloneCreationModel option) {
    final id = normalizeProvider(option.id);
    return normalizeProvider(model.id) == id ||
        normalizeProvider(model.capabilityProvider) == id;
  }

  bool isEligible(CloneCreationModel option) =>
      option.available && cloneEntitlement(option) == CloneEntitlement.allowed;
  final candidates = catalog.models.where(
    (model) =>
        (model.canQuickCloneForHabits || model.canTrainForHabits) &&
        cloneOptions.any(
          (option) => matches(model, option) && isEligible(option),
        ),
  );
  var model = catalog.current;
  if (model == null || !candidates.contains(model)) {
    if (candidates.isEmpty) {
      showNativeNotice(context, _noAvailableCloneModel);
      return false;
    }
    CallModel? candidate(CloneCreationModel option) =>
        candidates.where((item) => matches(item, option)).firstOrNull;
    final choice = await showCloneCreationSheet(
      context,
      port,
      isCurrent: hasOwner,
      includeModel: (option) => isEligible(option) && candidate(option) != null,
      resolveMethodsModel: (option) async =>
          isEligible(option) ? candidate(option) : null,
    );
    if (choice is! ClonePickerMethods) return false;
    await choice.sheetClosed;
    if (!context.mounted || !isCurrent()) return false;
    model = choice.model;
  }

  final selectedModel = model;
  if (selectedModel.canTrainForHabits) {
    if (selectedModel.canQuickCloneForHabits) {
      await openCloneMethods(
        context,
        model: selectedModel,
        isCurrent: hasOwner,
        onModelStarted: (_) {},
      );
    } else {
      await Navigator.of(context).push<ProfessionalCloneExit>(
        MaterialPageRoute(
          builder: (_) =>
              ProfessionalCloneRoute(model: selectedModel, fromMethod: true),
        ),
      );
    }
    return true;
  }

  // With professional training enabled the shared flow shows the quick-clone
  // result. Legacy models use the ordinary clone result for the same entry.
  final quick = isChatCloneModel(selectedModel);
  final selection = await _prepareDirectClone(
    context,
    port: port,
    target: normalizeProvider(selectedModel.capabilityProvider),
    displayedPrice: null,
    isCurrent: isCurrent,
    precheckReauthenticationBalance: quick,
    confirmQuickPayment: quick,
    checkEntryMembership: () {
      final commerce = providers.read(commerceRepositoryProvider);
      return checkCloneEntryMembership(
        context,
        load: commerce.membership,
        loadCatalog: commerce.catalog,
        isCurrent: isCurrent,
        upgrade: () => _openCloneMembership(context, isCurrent),
      );
    },
  );
  if (!context.mounted || !isCurrent() || selection == null) return false;
  final launch = selection.launch;
  if (launch == null) {
    showNativeNotice(
      context,
      selection.error.isNotEmpty
          ? selection.error
          : selection.entitlementDenied
          ? '当前会员权益暂不支持此声音克隆模型'
          : _noAvailableCloneModel,
    );
    return false;
  }
  await openCloneCreation(
    context,
    direct: true,
    targetModelId: launch.model.id,
    preparedSelection: selection,
  );
  return true;
}

Future<ProfessionalCloneExit?> _continueFromQuickClone(
  BuildContext context,
  CallModel model,
  ProfessionalCheckout checkout,
) => Navigator.of(context).push<ProfessionalCloneExit>(
  PageRouteBuilder(
    opaque: false,
    transitionDuration: Duration.zero,
    reverseTransitionDuration: Duration.zero,
    pageBuilder: (_, __, ___) => ProfessionalCloneRoute(
      model: model,
      fromQuickResult: true,
      checkout: checkout,
    ),
  ),
);

Future<CallModel?> openCloneCreation(
  BuildContext context, {
  VoidCallback? onFlowStarted,
  String? targetModelId,
  ValueChanged<String>? onModelStarted,
  Future<bool> Function(BuildContext)? onContinueProfessional,
  VoidCallback? onPublishedExit,
  bool returnSelectedProfessional = false,
  bool direct = false,
  int? displayedPricePoints,
  CloneCreationState? preparedSelection,
  bool quickReauthenticationConfirmed = false,
}) {
  Widget page(BuildContext _) => CloneCreationRoute(
    onFlowStarted: onFlowStarted,
    targetModelId: targetModelId,
    onModelStarted: onModelStarted,
    onContinueProfessional: onContinueProfessional,
    onPublishedExit: onPublishedExit,
    returnSelectedProfessional: returnSelectedProfessional,
    direct: direct,
    displayedPricePoints: displayedPricePoints,
    preparedSelection: preparedSelection,
    quickReauthenticationConfirmed: quickReauthenticationConfirmed,
  );
  return Navigator.of(context).push<CallModel>(
    direct
        ? MaterialPageRoute(builder: page)
        : PageRouteBuilder<CallModel>(
            opaque: false,
            transitionDuration: Duration.zero,
            reverseTransitionDuration: Duration.zero,
            pageBuilder: (context, _, __) => page(context),
          ),
  );
}

Future<ProfessionalCloneExit?> openCloneMethods(
  BuildContext context, {
  required CallModel model,
  required bool Function() isCurrent,
  required ValueChanged<String> onModelStarted,
  bool skipSingleMethodChooser = false,
}) async {
  final checkout = ProfessionalCheckout();
  ProfessionalCloneExit? exit;
  Future<void> start(
    BuildContext source,
    CloneMethod method,
    int? displayedPrice, {
    required bool quickReauthenticationConfirmed,
    bool fromChooser = true,
  }) async {
    if (!source.mounted || !isCurrent()) return;
    CloneCreationState? preparedSelection;
    if (method == CloneMethod.quick &&
        displayedPrice != null &&
        displayedPrice > 0) {
      final providers = ProviderScope.containerOf(source, listen: false);
      final owner = providers.read(loginEpochProvider);
      bool selectionIsCurrent() =>
          source.mounted &&
          isCurrent() &&
          owner == providers.read(loginEpochProvider) &&
          ModalRoute.of(source)?.isCurrent == true;
      final commerce = providers.read(commerceRepositoryProvider);
      final allowed = await checkCloneEntryMembership(
        source,
        load: commerce.membership,
        loadCatalog: commerce.catalog,
        isCurrent: selectionIsCurrent,
        upgrade: () => _openCloneMembership(source, selectionIsCurrent),
      );
      if (!allowed || !source.mounted || !selectionIsCurrent()) return;
      preparedSelection = await _prepareDirectClone(
        source,
        port: providers.read(cloneCreationPortProvider),
        target: model.capabilityProvider,
        displayedPrice: displayedPrice,
        isCurrent: selectionIsCurrent,
        precheckReauthenticationBalance: true,
        quickReauthenticationConfirmed: quickReauthenticationConfirmed,
      );
      if (!source.mounted ||
          !selectionIsCurrent() ||
          preparedSelection == null) {
        return;
      }
      if (preparedSelection.balanceCheckFailed) {
        showNativeNotice(source, preparedSelection.error);
        return;
      }
    }
    final professional =
        method == CloneMethod.professional ||
        method == CloneMethod.professionalRedo;
    if (!professional) {
      final upgradeCheckout = ProfessionalCheckout();
      await openCloneCreation(
        source,
        targetModelId: model.capabilityProvider,
        onModelStarted: onModelStarted,
        onPublishedExit: () => exit ??= ProfessionalCloneExit.voices,
        onContinueProfessional: method == CloneMethod.quick
            ? (resultContext) async {
                if (!isCurrent() || !resultContext.mounted) return false;
                onModelStarted(model.id);
                exit = await _continueFromQuickClone(
                  resultContext,
                  model,
                  upgradeCheckout,
                );
                return exit != null && isCurrent();
              }
            : null,
        direct: true,
        displayedPricePoints: displayedPrice,
        preparedSelection: preparedSelection,
        quickReauthenticationConfirmed: quickReauthenticationConfirmed,
      );
    }
    if (!source.mounted || !isCurrent()) return;
    if (professional) {
      onModelStarted(model.id);
      exit = await Navigator.of(source).push<ProfessionalCloneExit>(
        PageRouteBuilder(
          opaque: false,
          transitionDuration: Duration.zero,
          reverseTransitionDuration: Duration.zero,
          pageBuilder: (_, __, ___) => ProfessionalCloneRoute(
            model: model,
            fromMethod: true,
            checkout: checkout,
            restartReady: method == CloneMethod.professionalRedo,
          ),
        ),
      );
      if (fromChooser &&
          exit != null &&
          source.mounted &&
          isCurrent() &&
          ModalRoute.of(source)?.isCurrent == true) {
        Navigator.of(source).pop();
      }
    } else if (fromChooser &&
        exit == ProfessionalCloneExit.voices &&
        source.mounted &&
        isCurrent() &&
        ModalRoute.of(source)?.isCurrent == true) {
      Navigator.of(source).pop();
    }
  }

  final fallback = await Navigator.of(context).push<CloneMethod>(
    MaterialPageRoute(
      builder: (_) => CloneMethodPage(
        model: model,
        onStart: start,
        skipSingleMethodChooser: skipSingleMethodChooser,
      ),
    ),
  );
  if (fallback != null && context.mounted && isCurrent()) {
    if (fallback == CloneMethod.unavailable) {
      showNativeNotice(context, '当前无法使用 Drama 3 克隆，请稍后重试。');
    } else {
      await start(
        context,
        fallback,
        null,
        quickReauthenticationConfirmed: false,
        fromChooser: !skipSingleMethodChooser,
      );
    }
  }
  return exit;
}

Future<void> _openCloneMembership(
  BuildContext context,
  bool Function() isCurrent,
) async {
  if (!isCurrent()) return;
  await Navigator.of(context)
      .push<void>(MaterialPageRoute(builder: (_) => const MembershipRoute()));
}

Future<CloneCreationState?> _prepareDirectClone(
  BuildContext context, {
  required CloneCreationPort port,
  required String? target,
  required int? displayedPrice,
  required bool Function() isCurrent,
  bool precheckReauthenticationBalance = false,
  bool quickReauthenticationConfirmed = false,
  bool confirmQuickPayment = false,
  Future<bool> Function()? checkEntryMembership,
}) async {
  final controller = CloneCreationController(port);
  var selection = const CloneCreationState();
  final unsubscribe = controller.addListener((value) => selection = value);
  try {
    await controller.load();
    if (!context.mounted || !isCurrent()) return null;
    final latest = selection.models
        .where((model) => model.id == target)
        .firstOrNull;
    var reauthenticationConfirmed = quickReauthenticationConfirmed;
    if (checkEntryMembership != null) {
      if (selection.error.isNotEmpty) return selection;
      if (latest == null || !latest.available) {
        return selection.copy(error: _noAvailableCloneModel);
      }
      if (!await checkEntryMembership() || !context.mounted || !isCurrent()) {
        return null;
      }
      if (confirmQuickPayment &&
          cloneEntitlement(latest) == CloneEntitlement.allowed &&
          latest.hasPrice) {
        if (!await confirmQuickClonePayment(
              context,
              points: latest.pricePoints!,
              redo: latest.currentReady,
            ) ||
            !isCurrent()) {
          return null;
        }
        reauthenticationConfirmed = latest.currentReady;
      }
    }
    if (displayedPrice != null &&
        latest != null &&
        latest.pricePoints != displayedPrice) {
      return selection.copy(error: '克隆价格已更新，请返回选择方式后重新确认');
    }
    if (target != null &&
        selection.error.isEmpty &&
        !selection.entitlementDenied) {
      await controller.select(
        target,
        precheckReauthenticationBalance: precheckReauthenticationBalance,
      );
    }
    if (!context.mounted || !isCurrent()) return null;
    if (selection.confirmReauthentication) {
      if (!reauthenticationConfirmed) {
        final reauthenticate = await showDialog<bool>(
          context: context,
          builder: (_) =>
              CloneReauthenticationDialog(modelName: selection.selected!.name),
        );
        if (!isCurrent() || reauthenticate != true) return null;
      }
      await controller.confirmReauthentication();
    }
    return isCurrent() ? selection : null;
  } finally {
    unsubscribe();
    controller.dispose();
  }
}

class CloneCreationRoute extends ConsumerStatefulWidget {
  const CloneCreationRoute({
    super.key,
    this.onFlowStarted,
    this.targetModelId,
    this.onModelStarted,
    this.onContinueProfessional,
    this.onPublishedExit,
    this.returnSelectedProfessional = false,
    this.direct = false,
    this.displayedPricePoints,
    this.preparedSelection,
    this.quickReauthenticationConfirmed = false,
  });
  final String? targetModelId;
  final bool direct, returnSelectedProfessional;
  final bool quickReauthenticationConfirmed;
  final int? displayedPricePoints;
  final CloneCreationState? preparedSelection;
  final ValueChanged<String>? onModelStarted;
  final VoidCallback? onFlowStarted;
  final Future<bool> Function(BuildContext)? onContinueProfessional;
  final VoidCallback? onPublishedExit;
  @override
  ConsumerState<CloneCreationRoute> createState() => _CloneCreationRouteState();
}

class _CloneCreationRouteState extends ConsumerState<CloneCreationRoute> {
  CloneCreationLaunch? _launch;
  String _directError = '';
  late final int? _owner;
  @override
  void initState() {
    super.initState();
    _owner = ref.read(loginEpochProvider);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_current) return;
      final preparedSelection = widget.preparedSelection;
      if (preparedSelection == null) {
        _select(
          quickReauthenticationConfirmed: widget.quickReauthenticationConfirmed,
        );
      } else {
        _showDirectSelection(preparedSelection);
      }
    });
  }

  bool get _current => mounted && _owner == ref.read(loginEpochProvider);

  Future<void> _select({
    String initialError = '',
    bool quickReauthenticationConfirmed = false,
  }) async {
    if (!_current) return;
    if (widget.direct && initialError.isNotEmpty) {
      setState(() => _directError = initialError);
      return;
    }
    final allowed = await checkCloneEntryMembership(
      context,
      load: ref.read(commerceRepositoryProvider).membership,
      loadCatalog: ref.read(commerceRepositoryProvider).catalog,
      isCurrent: () => mounted && _owner == ref.read(loginEpochProvider),
      upgrade: _upgrade,
    );
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
    if (!allowed || !_current) {
      Navigator.pop(context);
      return;
    }
    if (widget.direct) {
      await _loadDirect(
        quickReauthenticationConfirmed: quickReauthenticationConfirmed,
      );
      return;
    }
    final selection = await showCloneCreationSheet(
      context,
      ref.read(cloneCreationPortProvider),
      initialError: initialError,
      targetModelId: widget.targetModelId,
      isCurrent: () => mounted && _owner == ref.read(loginEpochProvider),
      onUpgrade: _upgrade,
      chooseMethod:
          widget.targetModelId == null && !widget.returnSelectedProfessional
          ? _chooseMethod
          : null,
      resolveMethodsModel: widget.returnSelectedProfessional
          ? _resolveMethodsModel
          : null,
    );
    if (selection is ClonePickerMethods) await selection.sheetClosed;
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
    if (!_current) {
      Navigator.pop(context);
      return;
    }
    switch (selection) {
      case ClonePickerMethods(:final model):
        Navigator.pop(context, model);
      case ClonePickerLaunch(:final launch):
        _openLaunch(launch);
      case null:
        Navigator.pop(context);
    }
  }

  void _openLaunch(CloneCreationLaunch launch) {
    widget.onFlowStarted?.call();
    widget.onModelStarted?.call(launch.model.id);
    setState(() => _launch = launch);
  }

  Future<void> _loadDirect({
    required bool quickReauthenticationConfirmed,
  }) async {
    final selection = await _prepareDirectClone(
      context,
      port: ref.read(cloneCreationPortProvider),
      target: widget.targetModelId,
      displayedPrice: widget.displayedPricePoints,
      isCurrent: () => _current,
      quickReauthenticationConfirmed: quickReauthenticationConfirmed,
    );
    if (!mounted || !_current || ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    if (selection == null) {
      Navigator.pop(context);
    } else {
      _showDirectSelection(selection);
    }
  }

  void _showDirectSelection(CloneCreationState selection) {
    final launch = selection.launch;
    if (launch != null) {
      _openLaunch(launch);
    } else {
      setState(
        () => _directError = selection.error.isNotEmpty
            ? selection.error
            : selection.entitlementDenied
            ? '当前会员权益暂不支持此声音克隆模型'
            : '当前模型暂不可用，请返回后重试',
      );
    }
  }

  Future<CallModel?> _resolveMethodsModel(CloneCreationModel model) async {
    if (!model.available ||
        cloneEntitlement(model) != CloneEntitlement.allowed) {
      return null;
    }
    final catalog =
        ref.read(callModelControllerProvider).catalog ??
        await ref.read(callModelRepositoryProvider).load();
    final models = catalog.models;
    final id = normalizeProvider(model.id);
    final selected =
        models.where((item) => normalizeProvider(item.id) == id).firstOrNull ??
        models
            .where((item) => normalizeProvider(item.capabilityProvider) == id)
            .firstOrNull;
    return selected != null && isChatCloneModel(selected) ? selected : null;
  }

  Future<bool?> _chooseMethod(CloneCreationModel model) async {
    if (!mounted || _owner != ref.read(loginEpochProvider)) return null;
    final catalog = ref.read(callModelControllerProvider).catalog;
    final selected = catalog?.models
        .where(
          (item) => item.id == model.id || item.capabilityProvider == model.id,
        )
        .firstOrNull;
    if (selected == null || !isChatCloneModel(selected)) return false;
    var started = false;
    await openCloneMethods(
      context,
      model: selected,
      isCurrent: () => _current,
      onModelStarted: (id) {
        started = true;
        widget.onModelStarted?.call(id);
      },
    );
    return started ? true : null;
  }

  Future<void> _upgrade() => _openCloneMembership(context, () => _current);

  @override
  Widget build(BuildContext context) {
    final epoch = ref.watch(loginEpochProvider);
    ref.watch(cloneCreationPortProvider);
    if (epoch != _owner) {
      return DouPageLayout(
        child: Scaffold(
          appBar: NativePageAppBar(
            title: '会话已变化',
            textScaler: MediaQuery.textScalerOf(context),
          ),
          body: const Center(child: Text('请返回后重新进入')),
        ),
      );
    }
    final launch = _launch;
    if (launch == null) {
      if (widget.direct) {
        return NativePageBackground(
          child: Scaffold(
            backgroundColor: Colors.transparent,
            appBar: NativePageAppBar(
              title: '声音克隆',
              textScaler: MediaQuery.textScalerOf(context),
            ),
            body: Center(
              child: _directError.isEmpty
                  ? const CircularProgressIndicator(semanticsLabel: '正在检查克隆条件')
                  : Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_directError),
                          const SizedBox(height: 16),
                          NativeGradientAction(
                            label: '重试',
                            onPressed: () {
                              setState(() => _directError = '');
                              _select();
                            },
                          ),
                        ],
                      ),
                    ),
            ),
          ),
        );
      }
      return const Material(
        type: MaterialType.transparency,
        child: SizedBox.expand(),
      );
    }
    ref.watch(cloneFlowProvider(launch));
    return CloneFlowPage(
      key: ObjectKey(launch),
      preview: ref.watch(cloneFlowPreviewProvider),
      onContinueProfessional: widget.onContinueProfessional,
      onPublishedExit: widget.onPublishedExit,
      onCreationFailed: (launch.start != CloneCreationStart.authentication)
          ? (message) {
              setState(() => _launch = null);
              _select(initialError: message);
            }
          : null,
      controller: ref.read(cloneFlowProvider(launch).notifier),
    );
  }
}
