import '../../../../core/design/android_bundled_font.dart';

import 'package:flutter/material.dart';

import '../../../../core/design/dou/dou_modal_region.dart';
import '../../../contacts/domain/contact_phone_policy.dart';
import '../../../contacts/domain/contact_records.dart';
import '../../domain/habit_recording.dart';
import 'habit_surface.dart';

Future<HabitContact?> pickHabitContact(
  BuildContext context, {
  required List<HabitContact> existing,
  required Future<DeviceContactsSnapshot> Function() loadBook,
}) => showDouModalBottomSheet<HabitContact>(
  context: context,
  isScrollControlled: true,
  builder: (_) => _ContactSheet(existing: existing, loadBook: loadBook),
);

Future<HabitContact?> enterHabitContact(
  BuildContext context, {
  HabitContact? initial,
}) => showDouModalBottomSheet<HabitContact>(
  context: context,
  isScrollControlled: true,
  builder: (_) => _ManualSheet(initial: initial),
);

class _ContactSheet extends StatefulWidget {
  const _ContactSheet({required this.existing, required this.loadBook});
  final List<HabitContact> existing;
  final Future<DeviceContactsSnapshot> Function() loadBook;

  @override
  State<_ContactSheet> createState() => _ContactSheetState();
}

class _ContactSheetState extends State<_ContactSheet> {
  bool book = false;
  String query = '';
  Future<DeviceContactsSnapshot>? snapshot;

  List<HabitContact>? numberChoices;

  @override
  Widget build(BuildContext context) {
    if (numberChoices case final contacts?) {
      return _Sheet(
        title: '选择通话号码',
        children: [
          Text(
            '${contacts.first.name}有多个号码，请选这次通话使用的号码。',
            style: const TextStyle(color: habitMuted),
          ),
          const SizedBox(height: 8),
          _contactResults([
            for (final contact in contacts)
              ListTile(
                title: Text(contact.phone),
                trailing: const Icon(
                  Icons.chevron_right,
                  size: 18,
                  color: habitMuted,
                ),
                onTap: () => Navigator.pop(context, contact),
              ),
          ]),
        ],
      );
    }
    return _Sheet(
      title: '选择联系人',
      minHeight: 337,
      children: [
        TextField(
          onChanged: (value) => setState(() => query = value.trim()),
          decoration: _input('搜索姓名或号码'),
        ),
        const SizedBox(height: 26),
        DecoratedBox(
          decoration: BoxDecoration(
            color: const Color(0xffe9edf3),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Padding(
            padding: const EdgeInsets.all(3),
            child: Row(
              children: [
                _tab('已有联系人', !book, () => setState(() => book = false)),
                _tab(
                  '通讯录',
                  book,
                  () => setState(() {
                    book = true;
                    snapshot ??= widget.loadBook();
                  }),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (!book)
          ..._rows([
            for (final contact in widget.existing) [contact],
          ])
        else
          FutureBuilder<DeviceContactsSnapshot>(
            future: snapshot,
            builder: (context, result) {
              if (result.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              final data = result.data;
              if (data == null || !data.canRead) {
                return const Text('通讯录尚未授权。可选择已有联系人，或返回录音详情手动填写。');
              }
              return Column(children: _rows(_deviceGroups(data.rows)));
            },
          ),
      ],
    );
  }

  List<List<HabitContact>> _deviceGroups(List<DeviceContactRow> rows) {
    final contacts = <String, Map<String, HabitContact>>{};
    for (final (index, row) in rows.indexed) {
      final number = ContactPhonePolicy.resolve(
        row.phone,
        normalized: row.normalizedPhone,
      );
      if (number?.country != 'CN') continue;
      final contact = HabitContact.parse(
        row.name.trim().isEmpty ? '未知联系人' : row.name,
        number!.lookup,
      );
      if (contact == null) continue;
      final id = row.contactId.isEmpty
          ? 'row:$index'
          : 'contact:${row.contactId}';
      contacts
          .putIfAbsent(id, () => {})
          .putIfAbsent(contact.phone, () => contact);
    }
    return [for (final numbers in contacts.values) numbers.values.toList()];
  }

  Widget _tab(String label, bool selected, VoidCallback action) => Expanded(
    child: Semantics(
      selected: selected,
      child: TextButton(
        onPressed: action,
        style: TextButton.styleFrom(
          foregroundColor: selected ? const Color(0xff20344c) : habitMuted,
          backgroundColor: selected ? Colors.white : Colors.transparent,
          minimumSize: const Size(0, 32),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          textStyle: AndroidBundledFont.apply(const TextStyle(fontSize: 12)),
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelMedium
              ?.copyWith(fontSize: 12),
        ),
      ),
    ),
  );

  List<Widget> _rows(List<List<HabitContact>> groups) {
    final phoneQuery = RegExp(r'^[0-9+ ()（）.\-]+$').hasMatch(query)
        ? ContactPhonePolicy.directoryKey(query)
        : '';
    final matches = groups
        .where(
          (group) =>
              group.first.name.contains(query) ||
              (phoneQuery.isNotEmpty &&
                  group.any(
                    (contact) =>
                        ContactPhonePolicy.directoryKey(contact.phone)
                            .contains(phoneQuery),
                  )),
        )
        .toList();
    if (matches.isEmpty) {
      return [
        const ListTile(title: Text('没有找到联系人'), subtitle: Text('可返回录音详情手动填写')),
      ];
    }
    return [
      _contactResults([
        for (final group in matches)
          ListTile(
            leading: CircleAvatar(
              backgroundColor: const Color(0xffecf0f5),
              foregroundColor: habitMuted,
              child: Text(group.first.name.characters.first),
            ),
            title: Text(group.first.name),
            subtitle: Text(group.map((contact) => contact.phone).join(' / ')),
            trailing: const Icon(
              Icons.chevron_right,
              color: habitMuted,
              size: 18,
            ),
            onTap: group.length == 1
                ? () => Navigator.pop(context, group.single)
                : () => setState(() => numberChoices = group),
          ),
      ]),
    ];
  }
}

Widget _contactResults(List<Widget> rows) => Material(
  color: Colors.white,
  borderRadius: BorderRadius.circular(14),
  clipBehavior: Clip.antiAlias,
  child: Column(
    children: [
      for (final (index, row) in rows.indexed) ...[
        if (index > 0) const Divider(height: 1, indent: 14, endIndent: 14),
        row,
      ],
    ],
  ),
);

class _ManualSheet extends StatefulWidget {
  const _ManualSheet({this.initial});
  final HabitContact? initial;

  @override
  State<_ManualSheet> createState() => _ManualSheetState();
}

class _ManualSheetState extends State<_ManualSheet> {
  late final name = TextEditingController(text: widget.initial?.name);
  late final phone = TextEditingController(text: widget.initial?.phone);
  String? error;

  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _Sheet(
    title: '填写联系人',
    children: [
      const _FieldLabel('姓名或称呼'),
      TextField(controller: name, maxLength: 40, decoration: _input('例如：周岚')),
      const SizedBox(height: 15),
      const _FieldLabel('手机号码'),
      TextField(
        controller: phone,
        maxLength: 24,
        keyboardType: TextInputType.phone,
        decoration: _input('输入对方号码', error: error),
      ),
      const SizedBox(height: 40),
      HabitButton(
        '保存并关联',
        onPressed: () {
          final contact = HabitContact.parse(name.text, phone.text);
          if (contact != null) {
            Navigator.pop(context, contact);
          } else {
            setState(() => error = '请填写姓名和有效的手机号码');
          }
        },
      ),
    ],
  );
}

class _Sheet extends StatelessWidget {
  const _Sheet({
    required this.title,
    required this.children,
    this.minHeight = 0,
  });
  final String title;
  final List<Widget> children;
  final double minHeight;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.68,
          minHeight: minHeight,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(19, 16, 19, 30),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: '关闭',
                  onPressed: () => Navigator.pop(context),
                  icon: const CircleAvatar(
                    radius: 14,
                    backgroundColor: Color(0xffe9edf4),
                    child: Icon(
                      Icons.close,
                      color: Color(0xff7d8ba0),
                      size: 16,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ...children,
          ],
        ),
      ),
    ),
  );
}

InputDecoration _input(String hint, {String? error}) => InputDecoration(
  hintText: hint,
  hintStyle: const TextStyle(color: Color(0xff95a3b5), fontSize: 13),
  counterText: '',
  errorText: error,
  filled: true,
  fillColor: Colors.white,
  contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 13),
  border: OutlineInputBorder(
    borderRadius: BorderRadius.circular(10),
    borderSide: const BorderSide(color: Color(0xffe0e6ee)),
  ),
  enabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(10),
    borderSide: const BorderSide(color: Color(0xffe0e6ee)),
  ),
);

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.label);
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(label, style: const TextStyle(color: habitMuted, fontSize: 12)),
  );
}
