// Komponen bersama untuk menampilkan cabang dan status.
// BranchTitle menampilkan judul dan nama cabang aktif. branchOptions menyediakan
// pilihan cabang untuk dropdown. StatusLabel membedakan status biasa dan peringatan.

import 'package:flutter/material.dart';

import '../services/inventory_api.dart';

class StatusLabel extends StatelessWidget {
  const StatusLabel(this.text, {super.key, this.warning = false});
  final String text;
  final bool warning;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Container(
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: warning ? const Color(0xffffe5d9) : const Color(0xffe1f1e6),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: warning ? const Color(0xff8a3218) : const Color(0xff215538),
        ),
      ),
    ),
  );
}

final branchOptions = [
  for (final entry in branches.entries)
    DropdownMenuItem(value: entry.key, child: Text(entry.value)),
];

class BranchTitle extends StatelessWidget {
  const BranchTitle(this.title, this.api, {super.key});
  final String title;
  final InventoryApi api;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: Theme.of(context).textTheme.titleMedium),
      Text(api.branchName, style: Theme.of(context).textTheme.labelMedium),
    ],
  );
}
