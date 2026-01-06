import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:google_docs_clone/app/providers.dart';
import 'package:google_docs_clone/components/document/state/document_state.dart';
import 'package:uuid/uuid.dart';

final documentProvider =
    StateNotifierProvider.family<DocumentController, DocumentState, String>(
  (ref, documentId) => DocumentController(ref, documentId: documentId),
);

class DocumentController extends StateNotifier<DocumentState> {
  final Ref ref;
  final String _deviceId = const Uuid().v4();
  Timer? _debounce;

  late final StreamSubscription<dynamic>? _documentListener;
  late final StreamSubscription<dynamic>? _realtimeListener;

  DocumentController(this.ref, {required String documentId})
      : super(DocumentState(id: documentId)) {
    _setupDocument();
    _setupRealtimeListener();
  }

  /// Setup initial document state
  Future<void> _setupDocument() async {
    try {
      final docPageData = await ref.read(Repository.).getPage(state.id);

      final Document quillDoc = docPageData.content.isEmpty
          ? Document()..insert(0, '')
          : Document.fromDelta(docPageData.content);

      final quillController = QuillController(
        document: quillDoc,
        selection: const TextSelection.collapsed(offset: 0),
      );

      state = state.copyWith(
        documentPageData: docPageData,
        quillDocument: quillDoc,
        quillController: quillController,
        isSavedRemotely: true,
      );

      quillController.addListener(_onQuillChange);

      _documentListener = quillDoc.changes.listen((event) {
        final delta = event.item2;
        final source = event.item3;

        if (source != ChangeSource.LOCAL) return;

        _broadcastDelta(delta);
      });
    } on RepositoryException catch (e) {
      state = state.copyWith(error: AppError(message: e.message));
    }
  }

  /// Setup real-time updates listener
  Future<void> _setupRealtimeListener() async {
    final subscription = ref.read(Repository.database).subscribeToPage(pageId: state.id);
    _realtimeListener = subscription.stream.listen((event) {
      final dId = event.payload['deviceId'];
      if (_deviceId != dId) {
        final delta = Delta.fromJson(jsonDecode(event.payload['delta']));
        state.quillController?.compose(
          delta,
          state.quillController?.selection ?? const TextSelection.collapsed(offset: 0),
          ChangeSource.REMOTE,
        );
      }
    });
  }

  void _onQuillChange() {
    state = state.copyWith(isSavedRemotely: false);
    _debounceSave();
  }

  void _debounceSave({Duration duration = const Duration(seconds: 2)}) {
    if (_debounce?.isActive ?? false) _debounce?.cancel();
    _debounce = Timer(duration, saveDocument);
  }

  void setTitle(String title) {
    state = state.copyWith(
      documentPageData: state.documentPageData?.copyWith(title: title),
      isSavedRemotely: false,
    );
    _debounceSave(duration: const Duration(milliseconds: 500));
  }

  Future<void> _broadcastDelta(Delta delta) async {
    await ref.read(Repository.database).updateDelta(
          pageId: state.id,
          deltaData: DeltaData(
            user: ref.read(AppState.auth).user!.$id,
            delta: jsonEncode(delta.toJson()),
            deviceId: _deviceId,
          ),
        );
  }

  Future<void> saveDocument() async {
    if (state.documentPageData == null || state.quillDocument == null) {
      state = state.copyWith(
        error: AppError(message: 'Cannot save document, state is empty'),
      );
      return;
    }

    state = state.copyWith(
      documentPageData: state.documentPageData!.copyWith(
        content: state.quillDocument!.toDelta(),
      ),
    );

    try {
      await ref.read(Repository.database)
          .updatePage(documentId: state.id, documentPage: state.documentPageData!);
      state = state.copyWith(isSavedRemotely: true);
    } on RepositoryException catch (e) {
      state = state.copyWith(
        error: AppError(message: e.message),
        isSavedRemotely: false,
      );
    }
  }

  @override
  void dispose() {
    _documentListener?.cancel();
    _realtimeListener?.cancel();
    state.quillController?.removeListener(_onQuillChange);
    _debounce?.cancel();
    super.dispose();
  }
}
