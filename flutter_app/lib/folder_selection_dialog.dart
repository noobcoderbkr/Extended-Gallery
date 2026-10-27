import 'package:flutter/material.dart';

import 'backend.dart';

enum FolderChoice { add, openAll, openLatest }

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
  List<String> get folders => widget.folders;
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
    final overLimit = folders.length > maxGalleryFolders;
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
            '${folders.length} / $maxGalleryFolders',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w400,
              color: overLimit ? colors.error : colors.onSurfaceVariant,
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
                '기존 폴더와 합쳐 열거나, 방금 지정한 폴더만 열 수 있습니다.',
                'Open all folders together, or replace the list with your latest selection.',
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
                '방금 지정한 폴더 ${latestFolders.length}개',
                'Latest selection · ${countLabel(latestFolders.length)}',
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
              onPressed: folders.length < maxGalleryFolders
                  ? () => Navigator.pop(context, FolderChoice.add)
                  : null,
              icon: const Icon(Icons.add, size: 18),
              label: Text(t('폴더 추가', 'Add folders')),
            ),
            if (overLimit)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  t(
                    '합계가 20개를 넘습니다. 방금 지정한 폴더만 열거나 취소해 주세요.',
                    'The total exceeds 20 folders. Open only the latest selection or cancel.',
                  ),
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.4,
                    color: colors.error,
                  ),
                ),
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
        OutlinedButton(
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            textStyle: const TextStyle(
              fontFamily: 'Segoe UI',
              fontFamilyFallback: ['Malgun Gothic'],
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          onPressed: latestFolders.isNotEmpty
              ? () => Navigator.pop(context, FolderChoice.openLatest)
              : null,
          child: Text(t('방금 지정한 폴더만 열기', 'Open latest selection only')),
        ),
        FilledButton(
          onPressed: !overLimit && folders.isNotEmpty
              ? () => Navigator.pop(context, FolderChoice.openAll)
              : null,
          child: Text(
            t('${folders.length}개 폴더 열기', 'Open ${countLabel(folders.length)}'),
          ),
        ),
      ],
    );
  }
}
