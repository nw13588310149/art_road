// =============================================================================
// 管理员 / 校长端「宿舍管理」独立页面
//
// 入口：管理端首页快捷区「宿舍管理」→ controller.openDormManagement()
//      → mainView == dormManagement。返回：banner 左上角返回 → onBack。
//
// 版式沿用智慧校园二级页：banner + 4 张统计卡 + 左楼栋 / 右房间床位双栏。
// 新建楼栋、改楼栋、新建房间、改房间、批量建房、分床位均用右侧抽屉。
// =============================================================================

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:the_road_of_art_flutter/core/theme/app_font.dart';
import 'package:the_road_of_art_flutter/core/ui/ui.dart';
import 'package:the_road_of_art_flutter/core/widgets/app_loading_indicator.dart';

import '../../../core/constants/app_assets.dart';
import '../../../core/network/api_failure.dart';
import '../../shell/ui/shell_layout.dart';
import '../data/dorm_admin_data.dart';
import '../state/dorm_admin_controller.dart';
import 'widgets/smart_campus_page_banner.dart';
import 'widgets/smart_campus_stat_card.dart';

class AdminDormManagementView extends ConsumerWidget {
  const AdminDormManagementView({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ui = DashboardScaleScope.of(context).ui;
    final state = ref.watch(dormAdminControllerProvider);
    final controller = ref.read(dormAdminControllerProvider.notifier);
    final error = state.error;
    final selected = state.selected;

    return SmartCampusSecondaryPageShell(
      bodyTopClipRadius: 8,
      bodyScrollable: false,
      header: SmartCampusPageBanner(
        titleHorizontalInset: 168,
        title: '宿舍管理',
        subtitle: '建楼栋、房间、床位，给学生分床位',
        onBack: onBack,
        actions: [
          AppButton(
            label: '新建楼栋',
            icon: Icons.add_rounded,
            variant: AppButtonVariant.secondary,
            size: AppButtonSize.sm,
            onTap: () => unawaited(_editBuilding(context, ref)),
          ),
          AppButton(
            label: '批量建房',
            icon: Icons.apartment_outlined,
            size: AppButtonSize.sm,
            onTap: selected == null
                ? null
                : () => unawaited(_batchRooms(context, ref)),
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: SmartCampusStatCard(
                  backgroundAsset: AppAssets.dormCheckStatCard1,
                  label: '楼栋',
                  value: state.buildings.length,
                ),
              ),
              SizedBox(width: ui(12)),
              Expanded(
                child: SmartCampusStatCard(
                  backgroundAsset: AppAssets.dormCheckStatCard2,
                  label: '房间',
                  value: state.roomCount,
                ),
              ),
              SizedBox(width: ui(12)),
              Expanded(
                child: SmartCampusStatCard(
                  backgroundAsset: AppAssets.dormCheckStatCard3,
                  label: '床位',
                  value: state.bedCount,
                ),
              ),
              SizedBox(width: ui(12)),
              Expanded(
                child: SmartCampusStatCard(
                  backgroundAsset: AppAssets.dormCheckStatCard4,
                  label: '已入住',
                  value: state.occupiedCount,
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(left: AppSpace.s8, top: AppSpace.s8),
            child: Text(
              '宿管管哪几栋楼在「教师管理 → 任职设置」里选；这里改完查寝和学生的「我的宿舍」马上跟着变。',
              style: AppText.caption12,
            ),
          ),
          SizedBox(height: ui(16)),
          Expanded(
            child: MainContentLoadingShell(
              loading: state.loading && state.buildings.isEmpty,
              minHeight: ui(240),
              child: error != null && state.buildings.isEmpty
                  ? (isForbiddenError(error)
                        ? AppForbiddenState(description: error.toString())
                        : AppErrorState(
                            title: '宿舍管理加载失败',
                            description: error.toString(),
                            onRetry: controller.load,
                          ))
                  : _Body(
                      state: state,
                      onSelect: controller.select,
                      onAddBuilding: () =>
                          unawaited(_editBuilding(context, ref)),
                      onEditBuilding: (b) =>
                          unawaited(_editBuilding(context, ref, building: b)),
                      onDeleteBuilding: (b) =>
                          unawaited(_deleteBuilding(context, ref, b)),
                      onAddRoom: () => unawaited(_editRoom(context, ref)),
                      onEditRoom: (r) =>
                          unawaited(_editRoom(context, ref, room: r)),
                      onDeleteRoom: (r) =>
                          unawaited(_deleteRoom(context, ref, r)),
                      onBedTap: (bed) =>
                          unawaited(_onBedTap(context, ref, bed)),
                      onReloadRooms: controller.reloadRooms,
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _toast(BuildContext context, DormOutcome outcome) async {
    if (!context.mounted || outcome.message.isEmpty) return;
    outcome.ok
        ? AppToast.showSuccess(context, outcome.message)
        : AppToast.showError(context, outcome.message);
  }

  Future<void> _editBuilding(
    BuildContext context,
    WidgetRef ref, {
    DormBuilding? building,
  }) async {
    final saved = await showAppDrawer<bool>(
      context: context,
      builder: (_) => _BuildingDrawer(building: building),
    );
    if (saved != true || !context.mounted) return;
  }

  Future<void> _deleteBuilding(
    BuildContext context,
    WidgetRef ref,
    DormBuilding building,
  ) async {
    if (building.occupiedCount > 0) {
      AppToast.showError(context, '楼里还有学生入住，先把学生迁出');
      return;
    }
    final ok = await showAppConfirm(
      context: context,
      title: '删除楼栋',
      danger: true,
      message: '确认删除「${building.name}」？房间、床位和宿管对应一并去掉，操作不可恢复。',
      confirmLabel: '删除',
    );
    if (!ok || !context.mounted) return;
    final outcome = await ref
        .read(dormAdminControllerProvider.notifier)
        .deleteBuilding(building);
    if (!context.mounted) return;
    await _toast(context, outcome);
  }

  Future<void> _editRoom(
    BuildContext context,
    WidgetRef ref, {
    DormRoom? room,
  }) async {
    final building = ref.read(dormAdminControllerProvider).selected;
    if (building == null) {
      AppToast.showError(context, '先选一栋楼');
      return;
    }
    await showAppDrawer<bool>(
      context: context,
      builder: (_) => _RoomDrawer(building: building, room: room),
    );
  }

  Future<void> _deleteRoom(
    BuildContext context,
    WidgetRef ref,
    DormRoom room,
  ) async {
    if (room.occupiedCount > 0) {
      AppToast.showError(context, '房间里还有学生，先迁出');
      return;
    }
    final ok = await showAppConfirm(
      context: context,
      title: '删除房间',
      danger: true,
      message: '确认删除 ${room.name} 室？床位一并去掉。',
      confirmLabel: '删除',
    );
    if (!ok || !context.mounted) return;
    final outcome = await ref
        .read(dormAdminControllerProvider.notifier)
        .deleteRoom(room);
    if (!context.mounted) return;
    await _toast(context, outcome);
  }

  Future<void> _batchRooms(BuildContext context, WidgetRef ref) async {
    final building = ref.read(dormAdminControllerProvider).selected;
    if (building == null) return;
    await showAppDrawer<bool>(
      context: context,
      builder: (_) => _BatchDrawer(building: building),
    );
  }

  Future<void> _onBedTap(
    BuildContext context,
    WidgetRef ref,
    DormBed bed,
  ) async {
    if (bed.occupied) {
      final ok = await showAppConfirm(
        context: context,
        title: '迁出学生',
        danger: true,
        message:
            '确认把${bed.studentName}从 ${bed.bedNo} 号床迁出？迁出后可再分给其他学生。',
        confirmLabel: '迁出',
      );
      if (!ok || !context.mounted) return;
      final outcome = await ref
          .read(dormAdminControllerProvider.notifier)
          .assignBed(bed);
      if (!context.mounted) return;
      await _toast(context, outcome);
      return;
    }
    final building = ref.read(dormAdminControllerProvider).selected;
    final student = await showAppDrawer<DormStudentOption>(
      context: context,
      builder: (_) => _StudentPickerDrawer(
        gender: building?.gender ?? '',
        bedNo: bed.bedNo,
      ),
    );
    if (student == null || !context.mounted) return;
    final outcome = await ref
        .read(dormAdminControllerProvider.notifier)
        .assignBed(bed, studentId: student.id, studentName: student.name);
    if (!context.mounted) return;
    await _toast(context, outcome);
  }
}

class _Body extends StatelessWidget {
  const _Body({
    required this.state,
    required this.onSelect,
    required this.onAddBuilding,
    required this.onEditBuilding,
    required this.onDeleteBuilding,
    required this.onAddRoom,
    required this.onEditRoom,
    required this.onDeleteRoom,
    required this.onBedTap,
    required this.onReloadRooms,
  });

  final DormAdminState state;
  final ValueChanged<String> onSelect;
  final VoidCallback onAddBuilding;
  final ValueChanged<DormBuilding> onEditBuilding;
  final ValueChanged<DormBuilding> onDeleteBuilding;
  final VoidCallback onAddRoom;
  final ValueChanged<DormRoom> onEditRoom;
  final ValueChanged<DormRoom> onDeleteRoom;
  final ValueChanged<DormBed> onBedTap;
  final VoidCallback onReloadRooms;

  @override
  Widget build(BuildContext context) {
    if (state.buildings.isEmpty) {
      return AppCard(
        child: AppEmptyState(
          icon: Icons.apartment_outlined,
          title: '还没有宿舍楼',
          description: '先新建一栋楼，再按楼层批量建房或逐间添加。',
          actionLabel: '新建楼栋',
          onAction: onAddBuilding,
        ),
      );
    }

    return AppCard(
      padding: EdgeInsets.zero,
      bordered: false,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 220,
            child: _BuildingList(
              buildings: state.buildings,
              selectedId: state.selectedId,
              onSelect: onSelect,
              onEdit: onEditBuilding,
              onDelete: onDeleteBuilding,
            ),
          ),
          const VerticalDivider(
            width: 1,
            thickness: 1,
            color: AppColors.lineSoft,
          ),
          Expanded(
            child: _RoomPanel(
              state: state,
              onAddRoom: onAddRoom,
              onEditRoom: onEditRoom,
              onDeleteRoom: onDeleteRoom,
              onBedTap: onBedTap,
              onReload: onReloadRooms,
            ),
          ),
        ],
      ),
    );
  }
}

class _BuildingList extends StatelessWidget {
  const _BuildingList({
    required this.buildings,
    required this.selectedId,
    required this.onSelect,
    required this.onEdit,
    required this.onDelete,
  });

  final List<DormBuilding> buildings;
  final String? selectedId;
  final ValueChanged<String> onSelect;
  final ValueChanged<DormBuilding> onEdit;
  final ValueChanged<DormBuilding> onDelete;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpace.s16,
            AppSpace.s16,
            AppSpace.s16,
            AppSpace.s8,
          ),
          child: AppSectionTitle(title: '楼栋', note: '点选查看房间'),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.only(bottom: AppSpace.s12),
            itemCount: buildings.length,
            itemBuilder: (context, index) {
              final b = buildings[index];
              final selected = b.id == selectedId;
              return _BuildingTile(
                building: b,
                selected: selected,
                onTap: () => onSelect(b.id),
                onEdit: () => onEdit(b),
                onDelete: () => onDelete(b),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _BuildingTile extends StatelessWidget {
  const _BuildingTile({
    required this.building,
    required this.selected,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
  });

  final DormBuilding building;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final managers = building.managers.map((m) => m.name).join('、');
    return AppPressable(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(
          horizontal: AppSpace.s12,
          vertical: AppSpace.s4,
        ),
        padding: const EdgeInsets.fromLTRB(
          AppSpace.s12,
          AppSpace.s8,
          AppSpace.s8,
          AppSpace.s8,
        ),
        decoration: BoxDecoration(
          color: selected ? AppColors.brandTint : AppColors.surfaceSubtle,
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: Border.all(
            color: selected ? AppColors.brand : AppColors.lineSoft,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    building.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.3,
                      fontWeight: AppFont.w600,
                      color: selected ? AppColors.brand : AppColors.ink,
                      fontFamily: 'PingFang SC',
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${building.genderLabel} · ${building.roomCount} 间 · '
                    '${building.occupiedCount}/${building.bedCount} 床',
                    style: AppText.caption12,
                  ),
                  if (managers.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      '宿管 $managers',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.caption12.copyWith(
                        color: AppColors.textTertiary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Builder(
              builder: (anchor) => AppIconButton(
                icon: Icons.more_horiz_rounded,
                semanticLabel: '${building.name}更多操作',
                size: AppButtonSize.sm,
                filled: false,
                onTap: () async {
                  final picked = await showAppMenu<String>(
                    context: anchor,
                    width: 120,
                    items: const [
                      AppMenuItem(value: 'edit', label: '编辑'),
                      AppMenuItem(
                        value: 'delete',
                        label: '删除',
                        danger: true,
                      ),
                    ],
                  );
                  if (picked == 'edit') onEdit();
                  if (picked == 'delete') onDelete();
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RoomPanel extends StatelessWidget {
  const _RoomPanel({
    required this.state,
    required this.onAddRoom,
    required this.onEditRoom,
    required this.onDeleteRoom,
    required this.onBedTap,
    required this.onReload,
  });

  final DormAdminState state;
  final VoidCallback onAddRoom;
  final ValueChanged<DormRoom> onEditRoom;
  final ValueChanged<DormRoom> onDeleteRoom;
  final ValueChanged<DormBed> onBedTap;
  final VoidCallback onReload;

  @override
  Widget build(BuildContext context) {
    final building = state.selected;
    if (building == null) {
      return const AppEmptyState(
        icon: Icons.meeting_room_outlined,
        title: '先选一栋楼',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.s16,
            AppSpace.s16,
            AppSpace.s16,
            AppSpace.s8,
          ),
          child: Row(
            children: [
              Expanded(
                child: AppSectionTitle(
                  title: building.name,
                  note:
                      '${building.floorCount} 层 · ${building.roomCount} 间 · '
                      '空床 ${building.freeCount}',
                ),
              ),
              AppButton(
                label: '新建房间',
                icon: Icons.add_rounded,
                variant: AppButtonVariant.secondary,
                size: AppButtonSize.sm,
                onTap: onAddRoom,
              ),
            ],
          ),
        ),
        Expanded(
          child: MainContentLoadingShell(
            loading: state.roomsLoading && state.rooms.isEmpty,
            minHeight: 160,
            child: state.roomsError != null && state.rooms.isEmpty
                ? AppErrorState(
                    title: '房间加载失败',
                    description: state.roomsError.toString(),
                    onRetry: onReload,
                  )
                : state.rooms.isEmpty
                ? AppEmptyState(
                    icon: Icons.meeting_room_outlined,
                    title: '这栋楼还没有房间',
                    description: '可以逐间新建，也可以按楼层批量建房。',
                    actionLabel: '新建房间',
                    onAction: onAddRoom,
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpace.s16,
                      0,
                      AppSpace.s16,
                      AppSpace.s16,
                    ),
                    itemCount: state.floors.length,
                    itemBuilder: (context, index) {
                      final floor = state.floors[index];
                      return _FloorBlock(
                        floor: floor.floor,
                        rooms: floor.rooms,
                        busyBedId: state.busyBedId,
                        onEditRoom: onEditRoom,
                        onDeleteRoom: onDeleteRoom,
                        onBedTap: onBedTap,
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }
}

class _FloorBlock extends StatelessWidget {
  const _FloorBlock({
    required this.floor,
    required this.rooms,
    required this.busyBedId,
    required this.onEditRoom,
    required this.onDeleteRoom,
    required this.onBedTap,
  });

  final int floor;
  final List<DormRoom> rooms;
  final String? busyBedId;
  final ValueChanged<DormRoom> onEditRoom;
  final ValueChanged<DormRoom> onDeleteRoom;
  final ValueChanged<DormBed> onBedTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.s16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$floor 层', style: AppText.title16),
          const SizedBox(height: AppSpace.s8),
          Wrap(
            spacing: AppSpace.s12,
            runSpacing: AppSpace.s12,
            children: [
              for (final room in rooms)
                _RoomCard(
                  room: room,
                  busyBedId: busyBedId,
                  onEdit: () => onEditRoom(room),
                  onDelete: () => onDeleteRoom(room),
                  onBedTap: onBedTap,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RoomCard extends StatelessWidget {
  const _RoomCard({
    required this.room,
    required this.busyBedId,
    required this.onEdit,
    required this.onDelete,
    required this.onBedTap,
  });

  final DormRoom room;
  final String? busyBedId;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final ValueChanged<DormBed> onBedTap;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 220, maxWidth: 280),
      child: Container(
        padding: const EdgeInsets.all(AppSpace.s12),
        decoration: BoxDecoration(
          color: AppColors.surfaceSubtle,
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: Border.all(color: AppColors.lineSoft),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${room.name} 室',
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.3,
                      fontWeight: AppFont.w600,
                      color: AppColors.ink,
                      fontFamily: 'PingFang SC',
                    ),
                  ),
                ),
                Text(
                  '${room.occupiedCount}/${room.bedCount}',
                  style: AppText.caption12.copyWith(color: AppColors.brand),
                ),
                Builder(
                  builder: (anchor) => AppIconButton(
                    icon: Icons.more_horiz_rounded,
                    semanticLabel: '${room.name}室更多操作',
                    size: AppButtonSize.sm,
                    filled: false,
                    onTap: () async {
                      final picked = await showAppMenu<String>(
                        context: anchor,
                        width: 120,
                        items: const [
                          AppMenuItem(value: 'edit', label: '编辑'),
                          AppMenuItem(
                            value: 'delete',
                            label: '删除',
                            danger: true,
                          ),
                        ],
                      );
                      if (picked == 'edit') onEdit();
                      if (picked == 'delete') onDelete();
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.s8),
            Wrap(
              spacing: AppSpace.s8,
              runSpacing: AppSpace.s8,
              children: [
                for (final bed in room.beds)
                  _BedChip(
                    bed: bed,
                    busy: busyBedId == bed.id,
                    locked: busyBedId != null && busyBedId != bed.id,
                    onTap: () => onBedTap(bed),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _BedChip extends StatelessWidget {
  const _BedChip({
    required this.bed,
    required this.busy,
    required this.locked,
    required this.onTap,
  });

  final DormBed bed;
  final bool busy;
  final bool locked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final occupied = bed.occupied;
    final label = occupied ? '${bed.bedNo} · ${bed.studentName}' : '${bed.bedNo} 号空床';
    return Semantics(
      button: true,
      label: occupied ? '$label，点按迁出' : '$label，点按分床位',
      child: AppPressable(
        onTap: locked || busy ? null : onTap,
        child: Container(
          constraints: const BoxConstraints(minWidth: 88),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.s8,
            vertical: AppSpace.s8,
          ),
          decoration: BoxDecoration(
            color: occupied ? AppColors.brandTint : AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.control),
            border: Border.all(
              color: occupied ? AppColors.brand : AppColors.lineSoft,
            ),
          ),
          child: busy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.2,
                        fontWeight: AppFont.w500,
                        color: occupied ? AppColors.brand : AppColors.ink,
                        fontFamily: 'PingFang SC',
                      ),
                    ),
                    if (occupied && bed.className.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        bed.className,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.caption12.copyWith(
                          color: AppColors.textTertiary,
                        ),
                      ),
                    ],
                  ],
                ),
        ),
      ),
    );
  }
}

// —— 抽屉：楼栋 / 房间 / 批量 / 选学生 ————————————————————————————————

class _BuildingDrawer extends ConsumerStatefulWidget {
  const _BuildingDrawer({this.building});

  final DormBuilding? building;

  @override
  ConsumerState<_BuildingDrawer> createState() => _BuildingDrawerState();
}

class _BuildingDrawerState extends ConsumerState<_BuildingDrawer> {
  late final TextEditingController _name;
  late final TextEditingController _sort;
  late String _gender;
  String? _nameError;
  bool _saving = false;

  bool get _editing =>
      widget.building != null && widget.building!.id.isNotEmpty;

  @override
  void initState() {
    super.initState();
    final b = widget.building;
    _name = TextEditingController(text: _editing ? b!.name : '');
    _sort = TextEditingController(
      text: _editing ? '${b!.sort}' : '0',
    );
    _gender = _editing ? b!.gender : '';
  }

  @override
  void dispose() {
    _name.dispose();
    _sort.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _nameError = '请填写楼栋名称');
      return;
    }
    setState(() {
      _nameError = null;
      _saving = true;
    });
    final outcome = await ref
        .read(dormAdminControllerProvider.notifier)
        .saveBuilding(
          id: _editing ? widget.building!.id : null,
          name: name,
          gender: _gender,
          sort: int.tryParse(_sort.text.trim()) ?? 0,
        );
    if (!mounted) return;
    setState(() => _saving = false);
    if (!outcome.ok) {
      AppToast.showError(context, outcome.message);
      return;
    }
    AppToast.showSuccess(context, outcome.message);
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return AppDrawer(
      title: _editing ? '编辑楼栋' : '新建楼栋',
      subtitle: _editing ? widget.building!.name : '名称、性别与排序',
      actions: [
        AppButton(
          label: '取消',
          variant: AppButtonVariant.secondary,
          size: AppButtonSize.sm,
          onTap: _saving ? null : () => Navigator.of(context).pop(),
        ),
        AppButton(
          label: '保存',
          size: AppButtonSize.sm,
          loading: _saving,
          onTap: _saving ? null : _save,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppInputField(
            controller: _name,
            label: '楼栋名称',
            hint: '如：女生公寓3号楼',
            required: true,
            maxLength: 50,
            errorText: _nameError,
            onChanged: (_) {
              if (_nameError != null) setState(() => _nameError = null);
            },
          ),
          const SizedBox(height: AppSpace.s16),
          const AppFieldLabel('性别'),
          Wrap(
            spacing: AppSpace.s8,
            children: [
              for (final entry in const [
                ('', '不限'),
                ('女', '女'),
                ('男', '男'),
              ])
                AppChip(
                  label: entry.$2,
                  selected: _gender == entry.$1,
                  onTap: () => setState(() => _gender = entry.$1),
                ),
            ],
          ),
          const SizedBox(height: AppSpace.s16),
          AppInputField(
            controller: _sort,
            label: '排序',
            hint: '数字越小越靠前',
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          ),
        ],
      ),
    );
  }
}

class _RoomDrawer extends ConsumerStatefulWidget {
  const _RoomDrawer({required this.building, this.room});

  final DormBuilding building;
  final DormRoom? room;

  @override
  ConsumerState<_RoomDrawer> createState() => _RoomDrawerState();
}

class _RoomDrawerState extends ConsumerState<_RoomDrawer> {
  late final TextEditingController _floor;
  late final TextEditingController _name;
  late final TextEditingController _beds;
  String? _nameError;
  String? _floorError;
  String? _bedsError;
  bool _saving = false;

  bool get _editing => widget.room != null;

  @override
  void initState() {
    super.initState();
    final room = widget.room;
    _floor = TextEditingController(text: room == null ? '1' : '${room.floorNo}');
    _name = TextEditingController(text: room?.name ?? '');
    _beds = TextEditingController(
      text: room == null ? '4' : '${room.bedCount}',
    );
  }

  @override
  void dispose() {
    _floor.dispose();
    _name.dispose();
    _beds.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final floor = int.tryParse(_floor.text.trim()) ?? 0;
    final name = _name.text.trim();
    final beds = int.tryParse(_beds.text.trim()) ?? 0;
    String? floorError;
    String? nameError;
    String? bedsError;
    if (floor < 1 || floor > 50) floorError = '楼层在 1 至 50 之间';
    if (name.isEmpty) nameError = '请填写房号';
    if (beds < 1 || beds > 12) bedsError = '每间 1 至 12 张床';
    if (floorError != null || nameError != null || bedsError != null) {
      setState(() {
        _floorError = floorError;
        _nameError = nameError;
        _bedsError = bedsError;
      });
      return;
    }
    setState(() {
      _floorError = null;
      _nameError = null;
      _bedsError = null;
      _saving = true;
    });
    final outcome = await ref
        .read(dormAdminControllerProvider.notifier)
        .saveRoom(
          room: widget.room,
          floorNo: floor,
          name: name,
          bedCount: beds,
        );
    if (!mounted) return;
    setState(() => _saving = false);
    if (!outcome.ok) {
      AppToast.showError(context, outcome.message);
      return;
    }
    AppToast.showSuccess(context, outcome.message);
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return AppDrawer(
      title: _editing ? '编辑房间' : '新建房间',
      subtitle: widget.building.name,
      actions: [
        AppButton(
          label: '取消',
          variant: AppButtonVariant.secondary,
          size: AppButtonSize.sm,
          onTap: _saving ? null : () => Navigator.of(context).pop(),
        ),
        AppButton(
          label: '保存',
          size: AppButtonSize.sm,
          loading: _saving,
          onTap: _saving ? null : _save,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppInputField(
            controller: _floor,
            label: '楼层',
            required: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            errorText: _floorError,
          ),
          const SizedBox(height: AppSpace.s16),
          AppInputField(
            controller: _name,
            label: '房号',
            hint: '如：305',
            required: true,
            maxLength: 20,
            errorText: _nameError,
          ),
          const SizedBox(height: AppSpace.s16),
          AppInputField(
            controller: _beds,
            label: '床位数',
            hint: '1–12',
            required: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            errorText: _bedsError,
          ),
          if (_editing) ...[
            const SizedBox(height: AppSpace.s8),
            Text(
              '床数变多会补空床；变少只删号码最大的空床，有人住的不能减。',
              style: AppText.caption12,
            ),
          ],
        ],
      ),
    );
  }
}

class _BatchDrawer extends ConsumerStatefulWidget {
  const _BatchDrawer({required this.building});

  final DormBuilding building;

  @override
  ConsumerState<_BatchDrawer> createState() => _BatchDrawerState();
}

class _BatchDrawerState extends ConsumerState<_BatchDrawer> {
  final _from = TextEditingController(text: '1');
  final _to = TextEditingController(text: '1');
  final _perFloor = TextEditingController(text: '5');
  final _beds = TextEditingController(text: '4');
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _from.dispose();
    _to.dispose();
    _perFloor.dispose();
    _beds.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final from = int.tryParse(_from.text.trim()) ?? 0;
    final to = int.tryParse(_to.text.trim()) ?? 0;
    final perFloor = int.tryParse(_perFloor.text.trim()) ?? 0;
    final beds = int.tryParse(_beds.text.trim()) ?? 0;
    if (from < 1 || from > 50 || to < 1 || to > 50) {
      setState(() => _error = '楼层在 1 至 50 之间');
      return;
    }
    if (from > to) {
      setState(() => _error = '起始楼层不能高于结束楼层');
      return;
    }
    if (perFloor < 1 || perFloor > 40) {
      setState(() => _error = '每层 1 至 40 间');
      return;
    }
    if (beds < 1 || beds > 12) {
      setState(() => _error = '每间 1 至 12 张床');
      return;
    }
    if ((to - from + 1) * perFloor > 400) {
      setState(() => _error = '一次最多建 400 间');
      return;
    }
    setState(() {
      _error = null;
      _saving = true;
    });
    final outcome = await ref
        .read(dormAdminControllerProvider.notifier)
        .batchRooms(
          floorFrom: from,
          floorTo: to,
          roomsPerFloor: perFloor,
          bedCount: beds,
        );
    if (!mounted) return;
    setState(() => _saving = false);
    if (!outcome.ok) {
      AppToast.showError(context, outcome.message);
      return;
    }
    AppToast.showSuccess(context, outcome.message);
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return AppDrawer(
      title: '批量建房',
      subtitle: '${widget.building.name} · 房号 = 楼层×100+序号',
      actions: [
        AppButton(
          label: '取消',
          variant: AppButtonVariant.secondary,
          size: AppButtonSize.sm,
          onTap: _saving ? null : () => Navigator.of(context).pop(),
        ),
        AppButton(
          label: '开始建房',
          size: AppButtonSize.sm,
          loading: _saving,
          onTap: _saving ? null : _save,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: AppInputField(
                  controller: _from,
                  label: '起始楼层',
                  required: true,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                ),
              ),
              const SizedBox(width: AppSpace.s12),
              Expanded(
                child: AppInputField(
                  controller: _to,
                  label: '结束楼层',
                  required: true,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.s16),
          AppInputField(
            controller: _perFloor,
            label: '每层房间数',
            required: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          ),
          const SizedBox(height: AppSpace.s16),
          AppInputField(
            controller: _beds,
            label: '每间床位数',
            required: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          ),
          const SizedBox(height: AppSpace.s8),
          Text(
            '已有同名房号会跳过。例如 3 楼第 5 间是 305。',
            style: AppText.caption12,
          ),
          if (_error != null) ...[
            const SizedBox(height: AppSpace.s8),
            Text(_error!, style: AppText.caption12.copyWith(color: AppColors.danger)),
          ],
        ],
      ),
    );
  }
}

class _StudentPickerDrawer extends ConsumerWidget {
  const _StudentPickerDrawer({required this.gender, required this.bedNo});

  final String gender;
  final int bedNo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(dormStudentPickerProvider(gender));
    final controller = ref.read(dormStudentPickerProvider(gender).notifier);
    final note = gender.isEmpty ? '在籍且还没有床位' : '仅$gender生 · 在籍且还没有床位';

    return AppDrawer(
      title: '分到 $bedNo 号床',
      subtitle: note,
      scrollable: false,
      actions: [
        AppButton(
          label: '关闭',
          variant: AppButtonVariant.secondary,
          size: AppButtonSize.sm,
          onTap: () => Navigator.of(context).pop(),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSearchField(
            hint: '搜姓名或学号',
            onChanged: (v) => controller.setKeyword(v),
            onSubmitted: (v) => controller.setKeyword(v, immediate: true),
          ),
          const SizedBox(height: AppSpace.s12),
          Expanded(
            child: state.loading && state.records.isEmpty
                ? const AppSkeletonText(lines: 8)
                : state.error != null && state.records.isEmpty
                ? AppErrorState(
                    title: '学生列表加载失败',
                    description: state.error.toString(),
                    onRetry: controller.load,
                  )
                : state.records.isEmpty
                ? const AppEmptyState(
                    icon: Icons.person_search_outlined,
                    title: '没有可分床的学生',
                    description: '在籍学生都已有床位，或关键词没有匹配。',
                  )
                : NotificationListener<ScrollNotification>(
                    onNotification: (n) {
                      if (n.metrics.pixels >=
                          n.metrics.maxScrollExtent - 80) {
                        unawaited(controller.loadMore());
                      }
                      return false;
                    },
                    child: ListView.builder(
                      itemCount:
                          state.records.length + (state.loadingMore ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (index >= state.records.length) {
                          return const Padding(
                            padding: EdgeInsets.all(AppSpace.s16),
                            child: Center(
                              child: SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                            ),
                          );
                        }
                        final s = state.records[index];
                        return AppListRow(
                          title: s.name,
                          subtitle: [
                            if (s.className.isNotEmpty) s.className,
                            if (s.studentNo.isNotEmpty) s.studentNo,
                            if (s.gender.isNotEmpty) s.gender,
                          ].join(' · '),
                          chevron: true,
                          divider: true,
                          onTap: () => Navigator.of(context).pop(s),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
