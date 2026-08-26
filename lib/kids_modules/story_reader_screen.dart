import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';

class Story {
  final String title;
  final String emoji;
  final Color themeColor;
  final List<String> pages;

  Story({
    required this.title,
    required this.emoji,
    required this.themeColor,
    required this.pages,
  });
}

class StoryReaderScreen extends StatefulWidget {
  const StoryReaderScreen({super.key});

  @override
  State<StoryReaderScreen> createState() => _StoryReaderScreenState();
}

class _StoryReaderScreenState extends State<StoryReaderScreen> {
  final FlutterTts _tts = FlutterTts();
  final PageController _pageController = PageController();

  int _selectedStoryIndex = 0;
  int _currentPageIndex = 0;
  bool _isSpeaking = false;

  final List<Story> _stories = [
    Story(
      title: 'Leo the Friendly Lion',
      emoji: '🦁',
      themeColor: Colors.orange,
      pages: [
        'Once upon a time in a sunny forest, there lived a friendly lion named Leo.',
        'Leo loved to sit up straight and look at the beautiful butterflies fluttering by.',
        'Whenever Leo read his storybooks, he kept the books a safe distance from his eyes.',
        'Because Leo practiced good posture, he always had strong muscles and great energy!',
        'The End! Remember to sit tall and shine bright like Leo!',
      ],
    ),
    Story(
      title: 'Bella the Wise Owl',
      emoji: '🦉',
      themeColor: Colors.purple,
      pages: [
        'Deep in the starry night, Bella the Owl sat perched high up on a tall oak tree.',
        'Bella turned her pages gently and kept her head straight and aligned.',
        'She took breaks every 20 minutes to gaze at the twinkling stars far away.',
        'Her eyes stayed sharp and healthy because she cared for her posture every day.',
        'Good job reading! Give your neck a gentle stretch just like Bella!',
      ],
    ),
    Story(
      title: 'Sammy the Speedy Turtle',
      emoji: '🐢',
      themeColor: Colors.teal,
      pages: [
        'Sammy was a bright little turtle who loved solving fun puzzles.',
        'Even though Sammy had a heavy shell, he never slouched when sitting at his desk.',
        'He adjusted his chair so his feet touched the ground and his spine was straight.',
        'Sammy won every race because his back was strong and healthy!',
        'You are a posture champion too! Keep sitting tall!',
      ],
    ),
  ];

  @override
  void initState() {
    super.initState();
    _initTts();
  }

  Future<void> _initTts() async {
    try {
      await _tts.setLanguage("en-US");
      await _tts.setPitch(1.1);
      await _tts.setSpeechRate(0.42);
      _tts.setCompletionHandler(() {
        if (mounted) setState(() => _isSpeaking = false);
      });
    } catch (_) {}
  }

  Future<void> _speakCurrentPage() async {
    final story = _stories[_selectedStoryIndex];
    final text = story.pages[_currentPageIndex];

    if (_isSpeaking) {
      await _tts.stop();
      if (mounted) setState(() => _isSpeaking = false);
    } else {
      if (mounted) setState(() => _isSpeaking = true);
      await _tts.speak(text);
    }
  }

  @override
  void dispose() {
    _tts.stop();
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final currentStory = _stories[_selectedStoryIndex];

    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        title: Text('${currentStory.emoji} Interactive Storybook',
            style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
        backgroundColor: currentStory.themeColor.withValues(alpha: 0.8),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: Icon(_isSpeaking ? Icons.volume_up : Icons.volume_off, color: Colors.amberAccent),
            tooltip: 'Read Aloud (TTS)',
            onPressed: _speakCurrentPage,
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Story Selector Chips
            Container(
              height: 54,
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: _stories.length,
                itemBuilder: (context, index) {
                  final story = _stories[index];
                  final isSelected = index == _selectedStoryIndex;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8.0),
                    child: ChoiceChip(
                      label: Text('${story.emoji} ${story.title}'),
                      selected: isSelected,
                      selectedColor: story.themeColor,
                      backgroundColor: const Color(0xFF1E293B),
                      labelStyle: TextStyle(
                        color: isSelected ? Colors.white : Colors.white70,
                        fontWeight: FontWeight.bold,
                      ),
                      onSelected: (bool selected) {
                        if (selected) {
                          _tts.stop();
                          setState(() {
                            _selectedStoryIndex = index;
                            _currentPageIndex = 0;
                            _isSpeaking = false;
                          });
                          _pageController.jumpToPage(0);
                        }
                      },
                    ),
                  );
                },
              ),
            ),

            // Page View Container
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                itemCount: currentStory.pages.length,
                onPageChanged: (pageIndex) {
                  _tts.stop();
                  setState(() {
                    _currentPageIndex = pageIndex;
                    _isSpeaking = false;
                  });
                },
                itemBuilder: (context, index) {
                  final text = currentStory.pages[index];
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    margin: const EdgeInsets.all(20),
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E293B),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: currentStory.themeColor, width: 2),
                      boxShadow: [
                        BoxShadow(
                          color: currentStory.themeColor.withValues(alpha: 0.2),
                          blurRadius: 15,
                          spreadRadius: 3,
                        ),
                      ],
                    ),
                    child: Center(
                      child: SingleChildScrollView(
                        physics: const BouncingScrollPhysics(),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              currentStory.emoji,
                              style: const TextStyle(fontSize: 72),
                            ),
                            const SizedBox(height: 20),
                            Text(
                              text,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 18,
                                height: 1.5,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 24),
                            IconButton.filledTonal(
                              iconSize: 36,
                              icon: Icon(_isSpeaking ? Icons.pause : Icons.play_arrow),
                              color: currentStory.themeColor,
                              onPressed: _speakCurrentPage,
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),

            // Bottom Navigation Controls
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  ElevatedButton.icon(
                    onPressed: _currentPageIndex > 0
                        ? () {
                            _pageController.previousPage(
                              duration: const Duration(milliseconds: 300),
                              curve: Curves.easeInOut,
                            );
                          }
                        : null,
                    icon: const Icon(Icons.arrow_back),
                    label: const Text('Previous'),
                  ),
                  Text(
                    'Page ${_currentPageIndex + 1} of ${currentStory.pages.length}',
                    style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.bold),
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(backgroundColor: currentStory.themeColor),
                    onPressed: _currentPageIndex < currentStory.pages.length - 1
                        ? () {
                            _pageController.nextPage(
                              duration: const Duration(milliseconds: 300),
                              curve: Curves.easeInOut,
                            );
                          }
                        : null,
                    icon: const Icon(Icons.arrow_forward),
                    label: const Text('Next', style: TextStyle(color: Colors.white)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
