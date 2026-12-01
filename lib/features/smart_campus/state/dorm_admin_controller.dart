import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_failure.dart';
import '../../../core/network/api_response.dart';
import '../data/dorm_admin_data.dart';
import '../data/dorm_admin_repository.dart';

/// 写操作的结果：[ok] 为 false 时 [message] 是接口原话（409 等）。
typedef DormOutcome = ({bool ok, String message});

@immutable
class DormAdminState {
  const DormAdminState({
    this.loading = true,
    this.error,
    this.buildings = const <DormBuilding>[],
    this.selectedId,
    this.rooms = const <DormRoom>[],
    this.roomsLoading = false,
    this.roomsError,
    this.busyBedId,
  });

  final bool loading;
  final ApiFailure? error;
  final List<DormBuilding> buildings;
  final String? selectedId;

  /// 选中楼栋的房间，按楼层、房号排好。
  final List<DormRoom> rooms;
  final bool roomsLoading;
  final ApiFailure? roomsError;

  /// 正在分床位 / 迁出的床。
  final String? busyBedId;

  DormBuilding? get selected {
    for (final b in buildings) {
      if (b.id == selectedId) return b;
    }
    return null;
  }

  int get roomCount => buildings.fold(0, (sum, b) => sum + b.roomCount);
  int get bedCount => buildings.fold(0, (sum, b) => sum + b.bedCount);
  int get occupiedCount => buildings.fold(0, (sum, b) => sum + b.occupiedCount);

  /// 房间按楼层分组，楼层从低到高。
  List<({int floor, List<DormRoom> rooms})> get floors {
    final grouped = <int, List<DormRoom>>{};
    for (final room in rooms) {
      grouped.putIfAbsent(room.floorNo, () => <DormRoom>[]).add(room);
    }
    final keys = grouped.keys.toList()..sort();
    return [for (final k in keys) (floor: k, rooms: grouped[k]!)];
  }

  DormAdminState copyWith({
    bool? loading,
    ApiFailure? error,
    bool clearError = false,
    List<DormBuilding>? buildings,
    String? selectedId,
    bool clearSelected = false,
    List<DormRoom>? rooms,
    bool? roomsLoading,
    ApiFailure? roomsError,
    bool clearRoomsError = false,
    String? busyBedId,
    bool clearBusyBed = false,
  }) {
    return DormAdminState(
      loading: loading ?? this.loading,
      error: clearError ? null : (error ?? this.error),
      buildings: buildings ?? this.buildings,
      selectedId: clearSelected ? null : (selectedId ?? this.selectedId),
      rooms: rooms ?? this.rooms,
      roomsLoading: roomsLoading ?? this.roomsLoading,
      roomsError: clearRoomsError ? null : (roomsError ?? this.roomsError),
      busyBedId: clearBusyBed ? null : (busyBedId ?? this.busyBedId),
    );
  }
}

final dormAdminControllerProvider =
    StateNotifierProvider.autoDispose<DormAdminController, DormAdminState>(
      (ref) => DormAdminController(
        repository: ref.watch(dormAdminRepositoryProvider),
      )..load(),
    );

/// 管理端「宿舍管理」：楼栋一览、选中楼栋的房间与床位、分床位。
///
/// 每次写完都按接口返回刷新：房间用返回的那一行替换，楼栋的数字重新拉一览。
class DormAdminController extends StateNotifier<DormAdminState> {
  DormAdminController({required DormAdminRepository repository})
    : _repository = repository,
      super(const DormAdminState());

  final DormAdminRepository _repository;
  int _roomsToken = 0;

  Future<void> load() async {
    state = state.copyWith(loading: true, clearError: true);
    final ok = await _loadBuildings();
    if (!mounted || !ok) return;
    await _loadRooms();
  }

  /// 拉楼栋一览；选中的楼不在了就选第一栋。成功返回 true。
  Future<bool> _loadBuildings({String? select}) async {
    final resp = await _repository.buildingList();
    if (!mounted) return false;
    if (!resp.isSuccess) {
      state = state.copyWith(loading: false, error: ApiFailure.from(resp));
      return false;
    }
    final buildings = DormBuilding.parseList(resp.data);
    final wanted = select ?? state.selectedId;
    final keep = buildings.any((b) => b.id == wanted);
    final selectedId = keep
        ? wanted
        : (buildings.isEmpty ? null : buildings.first.id);
    final changed = selectedId != state.selectedId;
    state = state.copyWith(
      loading: false,
      clearError: true,
      buildings: buildings,
      selectedId: selectedId,
      clearSelected: selectedId == null,
      rooms: changed ? const <DormRoom>[] : null,
    );
    return true;
  }

  Future<void> _loadRooms() async {
    final id = state.selectedId;
    final token = ++_roomsToken;
    if (id == null) {
      state = state.copyWith(
        rooms: const <DormRoom>[],
        roomsLoading: false,
        clearRoomsError: true,
      );
      return;
    }
    state = state.copyWith(roomsLoading: true, clearRoomsError: true);
    final resp = await _repository.roomList(buildingId: id);
    if (!mounted || token != _roomsToken) return;
    if (!resp.isSuccess) {
      state = state.copyWith(
        roomsLoading: false,
        roomsError: ApiFailure.from(resp),
      );
      return;
    }
    state = state.copyWith(
      roomsLoading: false,
      rooms: DormRoom.parseList(resp.data),
    );
  }

  Future<void> reloadRooms() => _loadRooms();

  Future<void> select(String id) async {
    if (id == state.selectedId) return;
    state = state.copyWith(selectedId: id, rooms: const <DormRoom>[]);
    await _loadRooms();
  }

  /// 宿管任职改过之后刷新楼栋上的宿管名字。
  Future<void> refreshBuildings() => _loadBuildings();

  DormOutcome _failure(ApiResponse resp) =>
      (ok: false, message: resp.displayMsg);

  Future<DormOutcome> saveBuilding({
    String? id,
    required String name,
    required String gender,
    int sort = 0,
  }) async {
    final resp = await _repository.buildingSave(
      id: id,
      name: name,
      gender: gender,
      sort: sort,
    );
    if (!mounted) return (ok: resp.isSuccess, message: resp.displayMsg);
    if (!resp.isSuccess) return _failure(resp);
    final saved = DormBuilding.tryParse(resp.data);
    final creating = id == null || id.isEmpty;
    final previous = state.selectedId;
    await _loadBuildings(select: creating ? saved?.id : null);
    if (mounted && state.selectedId != previous) await _loadRooms();
    return (ok: true, message: creating ? '已新建「$name」' : '已保存「$name」');
  }

  Future<DormOutcome> deleteBuilding(DormBuilding building) async {
    final resp = await _repository.buildingDelete(id: building.id);
    if (!mounted) return (ok: resp.isSuccess, message: resp.displayMsg);
    if (!resp.isSuccess) return _failure(resp);
    final previous = state.selectedId;
    await _loadBuildings();
    if (mounted && state.selectedId != previous) await _loadRooms();
    return (ok: true, message: '已删除「${building.name}」');
  }

  void _putRoom(DormRoom room) {
    final rooms = [
      for (final r in state.rooms)
        if (r.id != room.id) r,
      if (room.buildingId.isEmpty || room.buildingId == state.selectedId) room,
    ]..sort(_compareRooms);
    state = state.copyWith(rooms: rooms);
  }

  Future<DormOutcome> saveRoom({
    DormRoom? room,
    required int floorNo,
    required String name,
    required int bedCount,
  }) async {
    final buildingId = state.selectedId;
    if (room == null && buildingId == null) {
      return (ok: false, message: '先选一栋楼');
    }
    final resp = await _repository.roomSave(
      id: room?.id,
      buildingId: room == null ? buildingId : null,
      floorNo: floorNo,
      name: name,
      bedCount: bedCount,
    );
    if (!mounted) return (ok: resp.isSuccess, message: resp.displayMsg);
    if (!resp.isSuccess) return _failure(resp);
    final saved = DormRoom.tryParse(resp.data);
    if (saved != null) {
      _putRoom(saved);
    } else {
      await _loadRooms();
    }
    await _loadBuildings();
    return (ok: true, message: room == null ? '已新建 $name 室' : '已保存 $name 室');
  }

  Future<DormOutcome> deleteRoom(DormRoom room) async {
    final resp = await _repository.roomDelete(id: room.id);
    if (!mounted) return (ok: resp.isSuccess, message: resp.displayMsg);
    if (!resp.isSuccess) return _failure(resp);
    state = state.copyWith(
      rooms: [
        for (final r in state.rooms)
          if (r.id != room.id) r,
      ],
    );
    await _loadBuildings();
    return (ok: true, message: '已删除 ${room.name} 室');
  }

  Future<DormOutcome> batchRooms({
    required int floorFrom,
    required int floorTo,
    required int roomsPerFloor,
    required int bedCount,
  }) async {
    final buildingId = state.selectedId;
    if (buildingId == null) return (ok: false, message: '先选一栋楼');
    final resp = await _repository.roomBatchSave(
      buildingId: buildingId,
      floorFrom: floorFrom,
      floorTo: floorTo,
      roomsPerFloor: roomsPerFloor,
      bedCount: bedCount,
    );
    if (!mounted) return (ok: resp.isSuccess, message: resp.displayMsg);
    if (!resp.isSuccess) return _failure(resp);
    final result = DormBatchResult.parse(resp.data);
    await _loadRooms();
    await _loadBuildings();
    final skipped = result.skipped > 0 ? '，${result.skipped} 间已有跳过' : '';
    return (ok: true, message: '已建 ${result.created} 间$skipped');
  }

  /// [studentId] 为空时迁出。
  Future<DormOutcome> assignBed(
    DormBed bed, {
    String studentId = '',
    String studentName = '',
  }) async {
    if (state.busyBedId != null) return (ok: false, message: '');
    state = state.copyWith(busyBedId: bed.id);
    final resp = await _repository.bedAssign(
      bedId: bed.id,
      studentId: studentId,
    );
    if (!mounted) return (ok: resp.isSuccess, message: resp.displayMsg);
    state = state.copyWith(clearBusyBed: true);
    if (!resp.isSuccess) {
      await _loadRooms();
      return _failure(resp);
    }
    final room = DormRoom.tryParse(resp.data);
    if (room != null) {
      _putRoom(room);
    } else {
      await _loadRooms();
    }
    await _loadBuildings();
    if (studentId.isEmpty) {
      return (ok: true, message: '${bed.studentName} 已迁出');
    }
    return (ok: true, message: '$studentName 已入住 ${bed.bedNo} 号床');
  }
}

int _compareRooms(DormRoom a, DormRoom b) {
  final floor = a.floorNo.compareTo(b.floorNo);
  if (floor != 0) return floor;
  final x = int.tryParse(a.name);
  final y = int.tryParse(b.name);
  if (x != null && y != null) return x.compareTo(y);
  return a.name.compareTo(b.name);
}

// —— 分床位时选学生 ——————————————————————————————————————————————————

@immutable
class DormStudentPickerState {
  const DormStudentPickerState({
    this.keyword = '',
    this.records = const <DormStudentOption>[],
    this.total = 0,
    this.page = 0,
    this.loading = true,
    this.loadingMore = false,
    this.error,
  });

  final String keyword;
  final List<DormStudentOption> records;
  final int total;
  final int page;
  final bool loading;
  final bool loadingMore;
  final ApiFailure? error;

  bool get hasMore => records.length < total;

  DormStudentPickerState copyWith({
    String? keyword,
    List<DormStudentOption>? records,
    int? total,
    int? page,
    bool? loading,
    bool? loadingMore,
    ApiFailure? error,
    bool clearError = false,
  }) {
    return DormStudentPickerState(
      keyword: keyword ?? this.keyword,
      records: records ?? this.records,
      total: total ?? this.total,
      page: page ?? this.page,
      loading: loading ?? this.loading,
      loadingMore: loadingMore ?? this.loadingMore,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

/// 按楼栋的性别过滤（空串不限）。
final dormStudentPickerProvider = StateNotifierProvider.autoDispose
    .family<DormStudentPickerController, DormStudentPickerState, String>(
      (ref, gender) => DormStudentPickerController(
        repository: ref.watch(dormAdminRepositoryProvider),
        gender: gender,
      )..load(),
    );

class DormStudentPickerController
    extends StateNotifier<DormStudentPickerState> {
  DormStudentPickerController({
    required DormAdminRepository repository,
    required this.gender,
  }) : _repository = repository,
       super(const DormStudentPickerState());

  static const pageSize = 20;
  static const _debounce = Duration(milliseconds: 300);

  final DormAdminRepository _repository;
  final String gender;
  Timer? _timer;
  int _token = 0;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// 输入时稍等再查，提交时立即查。
  void setKeyword(String keyword, {bool immediate = false}) {
    final text = keyword.trim();
    _timer?.cancel();
    if (text == state.keyword && !immediate) return;
    state = state.copyWith(keyword: text);
    if (immediate) {
      unawaited(load());
    } else {
      _timer = Timer(_debounce, () => unawaited(load()));
    }
  }

  Future<void> load() async {
    final token = ++_token;
    state = state.copyWith(loading: true, clearError: true);
    final resp = await _repository.unassignedStudents(
      keyword: state.keyword,
      gender: gender,
      size: pageSize,
    );
    if (!mounted || token != _token) return;
    if (!resp.isSuccess) {
      state = state.copyWith(loading: false, error: ApiFailure.from(resp));
      return;
    }
    final page = DormStudentPage.parse(resp.data);
    state = state.copyWith(
      loading: false,
      records: page.records,
      total: page.total,
      page: 1,
    );
  }

  Future<void> loadMore() async {
    if (state.loading || state.loadingMore || !state.hasMore) return;
    final token = _token;
    state = state.copyWith(loadingMore: true);
    final resp = await _repository.unassignedStudents(
      keyword: state.keyword,
      gender: gender,
      current: state.page + 1,
      size: pageSize,
    );
    if (!mounted || token != _token) return;
    if (!resp.isSuccess) {
      state = state.copyWith(loadingMore: false);
      return;
    }
    final page = DormStudentPage.parse(resp.data);
    state = state.copyWith(
      loadingMore: false,
      records: [...state.records, ...page.records],
      total: page.total,
      page: state.page + 1,
    );
  }
}
