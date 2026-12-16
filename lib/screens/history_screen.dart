import 'dart:io';

import 'package:flutter/material.dart';

import '../models/history_record.dart';
import '../services/history_service.dart';
import '../services/classifier_service.dart';
import 'nutrition_screen.dart';
import 'profile_screen.dart';
import 'result_screen.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key, required this.classifier});

  final ClassifierService classifier;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final HistoryService _historyService = HistoryService();

  List<HistoryRecord> _history = const [];
  bool _isLoading = true;
  String _selectedFilter = 'All';

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    setState(() => _isLoading = true);

    final history = await _historyService.getHistory();

    if (!mounted) return;

    setState(() {
      _history = history;
      _isLoading = false;
    });
  }

  List<HistoryRecord> get _filteredHistory {
    if (_selectedFilter == 'Date') {
      return [..._history]
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    }

    return _history;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F7F2),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Stack(
                children: [
                  _buildBottomDecoration(),
                  RefreshIndicator(
                    color: const Color(0xFF285F53),
                    backgroundColor: const Color(0xFFFBFAF6),
                    onRefresh: _loadHistory,
                    child: SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildHeader(),
                          const SizedBox(height: 18),
                          _buildFilters(),
                          const SizedBox(height: 18),
                          _buildContent(),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            _buildBottomNavigation(context),
          ],
        ),
      ),
    );
  }

  Widget _buildContent() {
    if (_isLoading) {
      return const Padding(
        padding: EdgeInsets.only(top: 90),
        child: Center(
          child: CircularProgressIndicator(
            color: Color(0xFF285F53),
          ),
        ),
      );
    }

    final items = _filteredHistory;

    if (items.isEmpty) {
      return _buildEmptyState();
    }

    return Column(
      children: items
          .map(
            (item) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _buildHistoryCard(item),
            ),
          )
          .toList(),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(

                'History',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF183B32),
                  height: 1.1,
                ),
              ),
              SizedBox(height: 6),
              Text(
                'Your food scans and nutrition records.',
                style: TextStyle(
                  fontSize: 14,
                  color: Color(0xFF78928B),
                ),
              ),
            ],
          ),
        ),
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: const Color(0xFFFBFAF6),
            shape: BoxShape.circle,
            border: Border.all(
              color: const Color(0xFFE1E5DE),
            ),
          ),
          child: const Icon(
            Icons.search_rounded,
            size: 23,
            color: Color(0xFF183B32),
          ),
        ),
      ],
    );
  }

  Widget _buildFilters() {
    const filters = [
      'All',
      'Food',
      'Date',
    ];

    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: filters.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final filter = filters[index];
          final selected = filter == _selectedFilter;

          return GestureDetector(
            onTap: () {
              setState(() {
                _selectedFilter = filter;
              });
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 18),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected
                    ? const Color(0xFF285F53)
                    : const Color(0xFFFBFAF6),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: selected
                      ? const Color(0xFF285F53)
                      : const Color(0xFFE0E5DF),
                ),
              ),
              child: Text(
                filter,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight:
                      selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected
                      ? Colors.white
                      : const Color(0xFF6D8179),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildHistoryCard(HistoryRecord item) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => _openHistoryResult(item),
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: const Color(0xFFFBFAF6),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: const Color(0xFFE0E5DF),
            ),
          ),
          child: Row(
            children: [
              _buildFoodThumbnail(item),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.prettyName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF38564E),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${(item.confidence * 100).round()}% confidence',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF5F8A7C),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _formatDate(item.createdAt),
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: Color(0xFF8B9892),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              IconButton(
                onPressed: () => _deleteHistory(item),
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  size: 21,
                  color: Color(0xFF9AA7A1),
                ),
                tooltip: 'Delete',
              ),
              const Icon(
                Icons.chevron_right_rounded,
                size: 25,
                color: Color(0xFF8BA198),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFoodThumbnail(HistoryRecord item) {
    return Container(
      width: 88,
      height: 88,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: const Color(0xFFE9EFE7),
        border: Border.all(
          color: const Color(0xFFDCE4DB),
        ),
      ),
      child: Image.file(
        File(item.imagePath),
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) {
          return const Center(
            child: Icon(
              Icons.image_not_supported_outlined,
              size: 34,
              color: Color(0xFF6F907F),
            ),
          );
        },
      ),
    );
  }

  Widget _buildEmptyState() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: 28,
        vertical: 48,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFFFBFAF6),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: const Color(0xFFE0E5DF),
        ),
      ),
      child: const Column(
        children: [
          Icon(
            Icons.history_rounded,
            size: 52,
            color: Color(0xFF9CB4AA),
          ),
          SizedBox(height: 14),
          Text(
            'No records yet',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: Color(0xFF38564E),
            ),
          ),
          SizedBox(height: 6),
          Text(
            'Your food scans will appear here\nafter you analyse a photo.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              height: 1.45,
              color: Color(0xFF82928B),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomNavigation(BuildContext context) {
    const items = [
      (Icons.home_outlined, 'Home'),
      (Icons.history_rounded, 'History'),
      (Icons.eco_outlined, 'Nutrition'),
      (Icons.person_outline_rounded, 'Profile'),
    ];

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 11),
      decoration: const BoxDecoration(
        color: Color(0xFFF8F7F2),
        border: Border(
          top: BorderSide(
            color: Color(0xFFE7E9E4),
          ),
        ),
      ),
      child: Row(
        children: List.generate(
          items.length,
          (index) {
            final selected = index == 1;
            final item = items[index];

            return Expanded(
              child: GestureDetector(
                onTap: () {
                  if (index == 0) {
                    Navigator.of(context).popUntil(
                      (route) => route.isFirst,
                    );
                    return;
                  }

                  if (index == 2) {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => NutritionScreen(classifier: widget.classifier),
                      ),
                    );
                    return;
                  }

                  if (index == 3) {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => ProfileScreen(classifier: widget.classifier),
                      ),
                    );
                    return;
                  }
                },
                behavior: HitTestBehavior.opaque,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      item.$1,
                      size: 25,
                      color: selected
                          ? const Color(0xFF17483F)
                          : const Color(0xFFAEB7B1),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      item.$2,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w500,
                        color: selected
                            ? const Color(0xFF17483F)
                            : const Color(0xFFA2ACA6),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildBottomDecoration() {
    return IgnorePointer(
      child: Align(
        alignment: Alignment.bottomRight,
        child: Padding(
          padding: const EdgeInsets.only(
            right: 18,
            bottom: 4,
          ),
          child: Opacity(
            opacity: 0.22,
            child: Icon(
              Icons.eco_outlined,
              size: 82,
              color: const Color(0xFFA8C3A0),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openHistoryResult(HistoryRecord item) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ResultScreen(
          prediction: item.toPrediction(),
        ),
      ),
    );

    if (mounted) {
      await _loadHistory();
    }
  }

  Future<void> _deleteHistory(HistoryRecord item) async {
    await _historyService.delete(item.id);
    await _loadHistory();
  }

  String _formatDate(DateTime date) {
    final now = DateTime.now();
    final localDate = date.toLocal();
    final today = DateTime(now.year, now.month, now.day);
    final itemDay = DateTime(
      localDate.year,
      localDate.month,
      localDate.day,
    );

    final difference = today.difference(itemDay).inDays;

    final hour = localDate.hour.toString().padLeft(2, '0');
    final minute = localDate.minute.toString().padLeft(2, '0');

    if (difference == 0) {
      return 'Today, $hour:$minute';
    }

    if (difference == 1) {
      return 'Yesterday, $hour:$minute';
    }

    return '${localDate.day.toString().padLeft(2, '0')}/'
        '${localDate.month.toString().padLeft(2, '0')}/'
        '${localDate.year}, $hour:$minute';
  }
}
