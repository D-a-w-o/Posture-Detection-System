import 'dart:math';
import 'package:flutter/material.dart';

class MathPuzzleScreen extends StatefulWidget {
  const MathPuzzleScreen({super.key});

  @override
  State<MathPuzzleScreen> createState() => _MathPuzzleScreenState();
}

class _MathPuzzleScreenState extends State<MathPuzzleScreen> {
  final Random _random = Random();
  int _num1 = 5;
  int _num2 = 3;
  String _operator = '+';
  int _correctAnswer = 8;
  List<int> _options = [];

  int _score = 0;
  int _streak = 0;
  String? _feedbackMessage;
  bool _isCorrect = false;
  bool _isAnswering = false;

  @override
  void initState() {
    super.initState();
    _generateNewProblem();
  }

  void _generateNewProblem() {
    _isAnswering = false;
    final operators = ['+', '-', '×'];
    _operator = operators[_random.nextInt(operators.length)];

    if (_operator == '+') {
      _num1 = _random.nextInt(15) + 1;
      _num2 = _random.nextInt(15) + 1;
      _correctAnswer = _num1 + _num2;
    } else if (_operator == '-') {
      _num1 = _random.nextInt(15) + 5;
      _num2 = _random.nextInt(_num1) + 1;
      _correctAnswer = _num1 - _num2;
    } else {
      _num1 = _random.nextInt(9) + 1;
      _num2 = _random.nextInt(9) + 1;
      _correctAnswer = _num1 * _num2;
    }

    Set<int> optionSet = {_correctAnswer};
    while (optionSet.length < 4) {
      int offset = _random.nextInt(7) - 3;
      if (offset == 0) offset = 1;
      int wrong = (_correctAnswer + offset).clamp(0, 100);
      optionSet.add(wrong);
    }

    _options = optionSet.toList()..shuffle();
    _feedbackMessage = null;
  }

  void _checkAnswer(int selected) {
    if (_isAnswering) return;
    _isAnswering = true;

    if (selected == _correctAnswer) {
      setState(() {
        _score += 10;
        _streak++;
        _isCorrect = true;
        _feedbackMessage = '🌟 Outstanding! Great Job! +10 Pts';
      });
    } else {
      setState(() {
        _streak = 0;
        _isCorrect = false;
        _feedbackMessage = '💡 Almost! Try the next one!';
      });
    }

    Future.delayed(const Duration(milliseconds: 1200), () {
      if (mounted) {
        setState(() {
          _generateNewProblem();
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        title: const Text('🧩 Math Quiz & Puzzles',
            style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
        backgroundColor: const Color(0xFF1E293B),
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.all(20.0),
          child: Column(
            children: [
              // Score & Streak Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E293B),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.amberAccent, width: 2),
                    ),
                    child: Column(
                      children: [
                        const Text('⭐ Score', style: TextStyle(color: Colors.white70, fontSize: 13)),
                        Text('$_score pts',
                            style: const TextStyle(
                                fontSize: 22, fontWeight: FontWeight.bold, color: Colors.amberAccent)),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E293B),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.orangeAccent, width: 2),
                    ),
                    child: Column(
                      children: [
                        const Text('🔥 Streak', style: TextStyle(color: Colors.white70, fontSize: 13)),
                        Text('$_streak Wins',
                            style: const TextStyle(
                                fontSize: 22, fontWeight: FontWeight.bold, color: Colors.orangeAccent)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // Problem Card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E293B),
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: Colors.tealAccent.withValues(alpha: 0.5), width: 2),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.tealAccent.withValues(alpha: 0.15),
                      blurRadius: 20,
                      spreadRadius: 4,
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    const Text('Solve the Problem:', style: TextStyle(color: Colors.white70, fontSize: 16)),
                    const SizedBox(height: 14),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '$_num1 $_operator $_num2 = ?',
                        style: const TextStyle(fontSize: 48, fontWeight: FontWeight.bold, color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Feedback Message Banner
              if (_feedbackMessage != null)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.all(14),
                  margin: const EdgeInsets.only(bottom: 20),
                  decoration: BoxDecoration(
                    color: _isCorrect ? Colors.green.withValues(alpha: 0.85) : Colors.orange.withValues(alpha: 0.85),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    _feedbackMessage!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                ),

              const SizedBox(height: 12),

              // 4 Option Buttons Grid
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 16,
                  mainAxisSpacing: 16,
                  childAspectRatio: 2.2,
                ),
                itemCount: _options.length,
                itemBuilder: (context, index) {
                  final option = _options[index];
                  return ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF1E293B),
                      foregroundColor: Colors.tealAccent,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                        side: const BorderSide(color: Colors.tealAccent, width: 2),
                      ),
                      elevation: 4,
                    ),
                    onPressed: _isAnswering ? null : () => _checkAnswer(option),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '$option',
                        style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}
