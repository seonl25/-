import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'dart:async';
import 'package:http/http.dart' as http;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SoonganApp());
}

class SoonganApp extends StatelessWidget {
  const SoonganApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SoonGan Plan AI',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: 'Inter',
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF6366F1),
          brightness: Brightness.light,
        ),
      ),
      home: const MainNavigation(),
    );
  }
}

enum TaskSort { az, za, oldest, newest, urgent }

class MainNavigation extends StatefulWidget {
  const MainNavigation({super.key});

  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends State<MainNavigation> {
  int _currentIndex = 0;
  List<Map<String, dynamic>> _todos = [];
  List<dynamic> _externalData = [];
  bool _isLoading = true;
  final String _storageKey = 'soongan_tasks_v6'; 
  TaskSort _currentSort = TaskSort.newest;

  @override
  void initState() {
    super.initState();
    _initApp();
  }

  Future<void> _initApp() async {
    await _loadLocalData();
    await _fetchExternalApi();
  }

  Future<void> _fetchExternalApi() async {
    try {
      final response = await http.get(Uri.parse('https://jsonplaceholder.typicode.com/posts?_limit=5'));
      if (response.statusCode == 200) {
        setState(() {
          _externalData = jsonDecode(response.body);
        });
      }
    } catch (e) {
      debugPrint("API Fetch Error: $e");
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _loadLocalData() async {
    final prefs = await SharedPreferences.getInstance();
    final String? savedData = prefs.getString(_storageKey);
    if (savedData != null) {
      setState(() {
        _todos = List<Map<String, dynamic>>.from(jsonDecode(savedData));
      });
    }
  }

  Future<void> _saveData() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_storageKey, jsonEncode(_todos));
  }

  Map<String, String> _analyzeTaskWithAI(String text) {
    String difficulty = "보통";
    String category = "일반";
    String priority = "널널한"; 
    
    DateTime today = DateTime.now();
    RegExp dateRegex = RegExp(r'(\d{1,2})[\/\-\.](\d{1,2})');
    Match? match = dateRegex.firstMatch(text);

    if (match != null) {
      try {
        int month = int.parse(match.group(1)!);
        int day = int.parse(match.group(2)!);
        DateTime dueDate = DateTime(today.year, month, day);
        
        if (dueDate.isBefore(DateTime(today.year, today.month, today.day))) {
          dueDate = DateTime(today.year + 1, month, day);
        }

        int diff = dueDate.difference(DateTime(today.year, today.month, today.day)).inDays;

        if (diff <= 2) {
          priority = "긴급";
        } else if (diff >= 3 && diff <= 5) {
          priority = "조금 급함";
        } else {
          priority = "널널한";
        }
      } catch (e) {
        debugPrint("Date Parsing Error: $e");
      }
    } else {
      if (text.contains("오늘") || text.contains("당장") || text.contains("지금")) {
        priority = "긴급";
      } else if (text.contains("내일") || text.contains("낼")) {
        priority = "조금 급함";
      }
    }

    if (text.length > 15 || text.contains("공부") || text.contains("개발")) {
      difficulty = "높음";
      category = "자기계발";
    } else if (text.contains("휴식") || text.contains("잠") || text.contains("커피")) {
      difficulty = "낮음";
      category = "리프레시";
    }

    return {"difficulty": difficulty, "category": category, "priority": priority};
  }

  void _addTodo(String text) {
    if (text.isEmpty) return;
    final aiResult = _analyzeTaskWithAI(text);
    
    setState(() {
      _todos.insert(0, {
        'id': DateTime.now().millisecondsSinceEpoch.toString(),
        'text': text,
        'desc': '',
        'done': false,
        'ai_difficulty': aiResult['difficulty'],
        'ai_category': aiResult['category'],
        'ai_priority': aiResult['priority'],
        'createdAt': DateTime.now().toIso8601String(),
      });
    });
    _saveData();
  }

  void _editTodo(String id, String newText, String newPriority) {
    setState(() {
      final index = _todos.indexWhere((t) => t['id'] == id);
      if (index != -1) {
        _todos[index]['text'] = newText;
        _todos[index]['ai_priority'] = newPriority;
        final aiResult = _analyzeTaskWithAI(newText);
        _todos[index]['ai_difficulty'] = aiResult['difficulty'];
        _todos[index]['ai_category'] = aiResult['category'];
      }
    });
    _saveData();
  }

  void _toggleTodo(String id, bool val) {
    setState(() {
      final index = _todos.indexWhere((t) => t['id'] == id);
      if (index != -1) _todos[index]['done'] = val;
    });
    _saveData();
  }

  void _deleteTodo(String id) {
    setState(() {
      _todos.removeWhere((t) => t['id'] == id);
    });
    _saveData();
  }

  void _clearAll() {
    setState(() => _todos.clear());
    _saveData();
  }

  List<Map<String, dynamic>> get _sortedTodos {
    List<Map<String, dynamic>> sorted = List.from(_todos);
    switch (_currentSort) {
      case TaskSort.az:
        sorted.sort((a, b) => a['text'].compareTo(b['text']));
        break;
      case TaskSort.za:
        sorted.sort((a, b) => b['text'].compareTo(a['text']));
        break;
      case TaskSort.oldest:
        sorted.sort((a, b) => a['createdAt'].compareTo(b['createdAt']));
        break;
      case TaskSort.newest:
        sorted.sort((a, b) => b['createdAt'].compareTo(a['createdAt']));
        break;
      case TaskSort.urgent:
        sorted.sort((a, b) {
          int priorityScore(String p) {
            if (p == "긴급") return 3;
            if (p == "조금 급함") return 2;
            return 1;
          }
          return priorityScore(b['ai_priority']).compareTo(priorityScore(a['ai_priority']));
        });
        break;
    }
    return sorted;
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final pages = [
      PlannerView(
        todos: _sortedTodos,
        externalData: _externalData,
        currentSort: _currentSort,
        onSortChanged: (sort) => setState(() => _currentSort = sort),
        onAdd: _addTodo,
        onEdit: _editTodo,
        onToggle: _toggleTodo,
        onDelete: _deleteTodo,
        onClearAll: _clearAll,
      ),
      InsightsView(todos: _todos),
    ];

    return Scaffold(
      backgroundColor: const Color(0xFF1E1B4B),
      body: SafeArea(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 400),
          child: Container(
            key: ValueKey(_currentIndex),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
            ),
            child: pages[_currentIndex],
          ),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (i) => setState(() => _currentIndex = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.bolt), label: '플랜'),
          NavigationDestination(icon: Icon(Icons.auto_graph), label: '인사이트'),
        ],
      ),
    );
  }
}

class PlannerView extends StatefulWidget {
  final List<Map<String, dynamic>> todos;
  final List<dynamic> externalData;
  final TaskSort currentSort;
  final Function(TaskSort) onSortChanged;
  final Function(String) onAdd;
  final Function(String, String, String) onEdit;
  final Function(String, bool) onToggle;
  final Function(String) onDelete;
  final VoidCallback onClearAll;

  const PlannerView({
    super.key,
    required this.todos,
    required this.externalData,
    required this.currentSort,
    required this.onSortChanged,
    required this.onAdd,
    required this.onEdit,
    required this.onToggle,
    required this.onDelete,
    required this.onClearAll,
  });

  @override
  State<PlannerView> createState() => _PlannerViewState();
}

class _PlannerViewState extends State<PlannerView> {
  final _ctrl = TextEditingController();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 16, 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text("오늘의 몰입", style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
                  Text("AI가 날짜를 분석합니다", style: TextStyle(fontSize: 13, color: Colors.grey)),
                ],
              ),
              Row(
                children: [
                  PopupMenuButton<TaskSort>(
                    icon: const Icon(Icons.sort_rounded, color: Color(0xFF6366F1)),
                    onSelected: widget.onSortChanged,
                    itemBuilder: (context) => [
                      const PopupMenuItem(value: TaskSort.newest, child: Text("최신순")),
                      const PopupMenuItem(value: TaskSort.oldest, child: Text("오래된순")),
                      const PopupMenuItem(value: TaskSort.urgent, child: Text("우선순위순")),
                      const PopupMenuItem(value: TaskSort.az, child: Text("이름순 (A-Z)")),
                      const PopupMenuItem(value: TaskSort.za, child: Text("이름순 (Z-A)")),
                    ],
                  ),
                  IconButton(
                    onPressed: widget.onClearAll,
                    icon: const Icon(Icons.delete_sweep_outlined, color: Colors.redAccent),
                  ),
                ],
              )
            ],
          ),
        ),
        
        Expanded(
          child: widget.todos.isEmpty
              ? const Center(child: Text("기록된 플랜이 없습니다."))
              : ListView.builder(
                  itemCount: widget.todos.length,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  itemBuilder: (context, i) {
                    final item = widget.todos[i];
                    return AnimatedTaskCard(
                      key: ValueKey(item['id']),
                      item: item,
                      onToggle: widget.onToggle,
                      onDelete: widget.onDelete,
                      onEdit: widget.onEdit,
                    );
                  },
                ),
        ),

        Padding(
          padding: const EdgeInsets.only(left: 20, right: 20, bottom: 20),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.grey[100],
              borderRadius: BorderRadius.circular(24),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _ctrl,
                    decoration: const InputDecoration(
                      hintText: "예: '12/25 크리스마스 선물'",
                      hintStyle: TextStyle(fontSize: 14),
                      border: InputBorder.none,
                    ),
                    onSubmitted: (val) {
                      widget.onAdd(val);
                      _ctrl.clear();
                    },
                  ),
                ),
                IconButton(
                  onPressed: () {
                    widget.onAdd(_ctrl.text);
                    _ctrl.clear();
                  },
                  icon: const Icon(Icons.auto_awesome, color: Color(0xFF6366F1)),
                )
              ],
            ),
          ),
        )
      ],
    );
  }
}

class AnimatedTaskCard extends StatefulWidget {
  final Map<String, dynamic> item;
  final Function(String, bool) onToggle;
  final Function(String) onDelete;
  final Function(String, String, String) onEdit;

  const AnimatedTaskCard({
    super.key,
    required this.item,
    required this.onToggle,
    required this.onDelete,
    required this.onEdit,
  });

  @override
  State<AnimatedTaskCard> createState() => _AnimatedTaskCardState();
}

class _AnimatedTaskCardState extends State<AnimatedTaskCard> with SingleTickerProviderStateMixin {
  late AnimationController _expandController;
  late Animation<double> _animation;
  bool _isExpanded = false;

  @override
  void initState() {
    super.initState();
    _expandController = AnimationController(vsync: this, duration: const Duration(milliseconds: 300));
    _animation = CurvedAnimation(parent: _expandController, curve: Curves.easeInOut);
  }

  @override
  void dispose() {
    _expandController.dispose();
    super.dispose();
  }

  void _toggleExpand() {
    setState(() {
      _isExpanded = !_isExpanded;
      if (_isExpanded) _expandController.forward();
      else _expandController.reverse();
    });
  }

  void _showEditDialog() {
    final editCtrl = TextEditingController(text: widget.item['text']);
    String selectedPriority = widget.item['ai_priority'] ?? "널널한";

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            title: const Text("플랜 수정"),
            scrollable: true, 
            content: Padding(
              padding: const EdgeInsets.only(top: 8.0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: editCtrl,
                    decoration: const InputDecoration(
                      labelText: "할 일 내용",
                      border: OutlineInputBorder(),
                    ),
                    maxLines: null,
                  ),
                  const SizedBox(height: 24),
                  const Text("긴급도 변경", style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.indigo)),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: ["널널한", "조금 급함", "긴급"].map((p) {
                      final isSelected = selectedPriority == p;
                      return ChoiceChip(
                        label: Text(p),
                        selected: isSelected,
                        onSelected: (val) {
                          if (val) setDialogState(() => selectedPriority = p);
                        },
                      );
                    }).toList(),
                  )
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context), child: const Text("취소")),
              ElevatedButton(
                onPressed: () {
                  widget.onEdit(widget.item['id'], editCtrl.text, selectedPriority);
                  Navigator.pop(context);
                },
                child: const Text("수정 완료"),
              ),
            ],
          );
        }
      ),
    );
  }

  Color _getPriorityColor(String priority) {
    if (priority == "긴급") return Colors.redAccent;
    if (priority == "조금 급함") return Colors.orangeAccent;
    return Colors.green;
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final String priority = item['ai_priority'] ?? "널널한";
    final Color priorityColor = _getPriorityColor(priority);

    return GestureDetector(
      onTap: _toggleExpand,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: item['done'] ? Colors.grey[50] : Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 8, offset: const Offset(0, 2))
          ],
          border: Border.all(
            color: priority == "긴급" ? Colors.red.withValues(alpha: 0.2) : Colors.grey[200]!,
            width: priority == "긴급" ? 1.5 : 1,
          ),
        ),
        child: Column(
          children: [
            Row(
              children: [
                Checkbox(
                  value: item['done'],
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                  onChanged: (v) => widget.onToggle(item['id'], v!),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item['text'],
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                          decoration: item['done'] ? TextDecoration.lineThrough : null,
                          color: item['done'] ? Colors.grey : Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: priorityColor.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              priority,
                              style: TextStyle(fontSize: 10, color: priorityColor, fontWeight: FontWeight.bold),
                            ),
                          ),
                          if (item['ai_category'] != "일반") ...[
                            const SizedBox(width: 8),
                            Text("#${item['ai_category']}", style: const TextStyle(fontSize: 10, color: Colors.grey)),
                          ]
                        ],
                      ),
                    ],
                  ),
                ),
                // KEBAB MENU
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert, size: 20, color: Colors.grey),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  onSelected: (val) {
                    if (val == 'edit') _showEditDialog();
                    if (val == 'delete') widget.onDelete(item['id']);
                  },
                  itemBuilder: (context) => [
                    const PopupMenuItem(
                      value: 'edit', 
                      child: Row(children: [Icon(Icons.edit_outlined, size: 18), SizedBox(width: 8), Text("수정")])
                    ),
                    const PopupMenuItem(
                      value: 'delete', 
                      child: Row(children: [Icon(Icons.delete_outline, size: 18, color: Colors.red), SizedBox(width: 8), Text("삭제", style: TextStyle(color: Colors.red))])
                    ),
                  ],
                ),
              ],
            ),
            SizeTransition(
              sizeFactor: _animation,
              child: Padding(
                padding: const EdgeInsets.only(top: 12, left: 48),
                child: Column(
                  children: [
                    const Divider(),
                    Row(
                      children: [
                        const Icon(Icons.calendar_today, size: 12, color: Colors.grey),
                        const SizedBox(width: 4),
                        Text("생성일: ${item['createdAt'].toString().substring(0,10)}", style: const TextStyle(fontSize: 11, color: Colors.grey)),
                        const Spacer(),
                        const Icon(Icons.bolt, size: 12, color: Colors.grey),
                        const SizedBox(width: 4),
                        Text("난이도: ${item['ai_difficulty']}", style: const TextStyle(fontSize: 11, color: Colors.grey)),
                      ],
                    ),
                  ],
                ),
              ),
            )
          ],
        ),
      ),
    );
  }
}

class InsightsView extends StatelessWidget {
  final List<Map<String, dynamic>> todos;
  const InsightsView({super.key, required this.todos});

  @override
  Widget build(BuildContext context) {
    int total = todos.length;
    int done = todos.where((t) => t['done']).length;
    double progress = total == 0 ? 0 : done / total;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(30.0),
      child: Column(
        children: [
          const Text("나의 몰입 요약", style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          const Text("분석된 기한에 따라 할 일을 관리하세요", style: TextStyle(color: Colors.grey)),
          const SizedBox(height: 40),
          
          // LARGER PROGRESS CIRCLE
          SizedBox(
            width: 220, // Increased size
            height: 220, // Increased size
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: progress),
              duration: const Duration(milliseconds: 1000),
              curve: Curves.easeOutCubic,
              builder: (context, value, child) => Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 200, // Inner ring padding
                    height: 200,
                    child: CircularProgressIndicator(
                      value: value,
                      strokeWidth: 16, // Thicker stroke for visibility
                      strokeCap: StrokeCap.round,
                      backgroundColor: Colors.grey[100],
                      color: const Color(0xFF6366F1),
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        "${(value * 100).toInt()}%",
                        style: const TextStyle(fontSize: 48, fontWeight: FontWeight.bold, letterSpacing: -1),
                      ),
                      const Text("달성완료", style: TextStyle(color: Colors.grey, fontSize: 14, fontWeight: FontWeight.w500)),
                    ],
                  ),
                ],
              ),
            ),
          ),
          
          const SizedBox(height: 50),
          _buildStatCard("긴급 건수", "${todos.where((t) => t['ai_priority'] == "긴급").length}", Colors.redAccent),
          _buildStatCard("조금 급함", "${todos.where((t) => t['ai_priority'] == "조금 급함").length}", Colors.orangeAccent),
          _buildStatCard("널널한 일정", "${todos.where((t) => t['ai_priority'] == "널널한").length}", Colors.green),
          const SizedBox(height: 20),
          const Divider(),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _simpleCol("전체", "$total"),
              _simpleCol("완료", "$done"),
              _simpleCol("잔여", "${total - done}"),
            ],
          )
        ],
      ),
    );
  }

  Widget _buildStatCard(String label, String value, Color color) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(15),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontWeight: FontWeight.w500)),
          Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: color)),
        ],
      ),
    );
  }

  Widget _simpleCol(String label, String val) {
    return Column(
      children: [
        Text(label, style: const TextStyle(color: Colors.grey, fontSize: 12)),
        const SizedBox(height: 5),
        Text(val, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
      ],
    );
  }
}