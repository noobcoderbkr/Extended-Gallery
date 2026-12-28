import 'package:flutter/material.dart';

enum FolderChoice { add, openAll }

class FolderSelectionResult {
  FolderSelectionResult(this.choice, List<String> folders)
    : folders = List.unmodifiable(folders);
  final FolderChoice choice;
  final List<String> folders;
}

String folderIdentity(String path) =>
    path.replaceAll('\\', '/').replaceFirst(RegExp(r'/+$'), '').toLowerCase();

List<String> uniqueFolderPaths(Iterable<String> paths) {
  final seen = <String>{};
  return paths.where((path) => seen.add(folderIdentity(path))).toList();
}

class FolderSelectionDialog extends StatefulWidget {
  const FolderSelectionDialog({
    super.key,
    required this.folders,
    required this.latestFolders,
    required this.english,
  });
  final List<String> folders;
  final List<String> latestFolders;
  final bool english;

  @override
  State<FolderSelectionDialog> createState() => _FolderSelectionDialogState();
}

class _FolderSelectionDialogState extends State<FolderSelectionDialog> {
  final _scroll = ScrollController();
  late final List<String> folders = List.of(widget.folders);
  List<String> get latestFolders => widget.latestFolders;
  bool get english => widget.english;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  String t(String ko, String en) => english ? en : ko;
  String countLabel(int n) => n == 1 ? '1 folder' : '$n folders';

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final latest = latestFolders.map(folderIdentity).toSet();
    final displayFolders = [
      ...folders.where((path) => latest.contains(folderIdentity(path))),
      ...folders.where((path) => !latest.contains(folderIdentity(path))),
    ];
    return AlertDialog(
      constraints: const BoxConstraints(maxWidth: 560),
      scrollable: true,
      title: Row(
        children: [
          Expanded(child: Text(t('폴더 열기', 'Open folders'))),
          Text(
            t('${folders.length}개', countLabel(folders.length)),
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w400,
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
      contentPadding: const EdgeInsets.fromLTRB(24, 12, 24, 4),
      content: SizedBox(
        width: 512,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              t(
                '열 폴더를 확인하세요. 목록에서 제거해도 실제 폴더는 삭제되지 않습니다.',
                'Review the folders to open. Removing a folder from this list does not delete it.',
              ),
              style: TextStyle(
                fontSize: 13,
                height: 1.5,
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              t(
                '선택한 폴더 ${folders.length}개',
                'Selected · ${countLabel(folders.length)}',
              ),
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: (folders.length.clamp(1, 3) * 46).toDouble(),
              child: Scrollbar(
                controller: _scroll,
                thumbVisibility: folders.length > 3,
                child: ListView.builder(
                  controller: _scroll,
                  itemCount: folders.length,
                  itemBuilder: (context, index) {
                    final path = displayFolders[index];
                    final parts = path
                        .split(RegExp(r'[\\/]'))
                        .where((part) => part.isNotEmpty);
                    final name = parts.isEmpty ? path : parts.last;
                    final isLatest = latest.contains(folderIdentity(path));
                    return Tooltip(
                      message: path,
                      child: SizedBox(
                        height: 46,
                        child: Row(
                          children: [
                            Icon(
                              Icons.folder_outlined,
                              size: 18,
                              color: colors.onSurfaceVariant,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 13),
                                  ),
                                  Text(
                                    path,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (isLatest)
                              Padding(
                                padding: const EdgeInsets.only(
                                  left: 10,
                                  right: 12,
                                ),
                                child: Text(
                                  t('방금 지정', 'Latest'),
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            IconButton(
                              tooltip: t('목록에서 제거', 'Remove from list'),
                              onPressed: () => setState(() {
                                folders.removeWhere(
                                  (item) =>
                                      folderIdentity(item) ==
                                      folderIdentity(path),
                                );
                              }),
                              icon: const Icon(
                                Icons.close,
                                size: 18,
                                color: Color(0xffd32f2f),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: 4),
            TextButton.icon(
              onPressed: () => Navigator.pop(
                context,
                FolderSelectionResult(FolderChoice.add, folders),
              ),
              icon: const Icon(Icons.add, size: 18),
              label: Text(t('폴더 추가', 'Add folders')),
            ),
          ],
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t('취소', 'Cancel')),
        ),
        FilledButton(
          onPressed: folders.isNotEmpty
              ? () => Navigator.pop(
                  context,
                  FolderSelectionResult(FolderChoice.openAll, folders),
                )
              : null,
          child: Text(
            t('${folders.length}개 폴더 열기', 'Open ${countLabel(folders.length)}'),
          ),
        ),
      ],
    );
  }
}
