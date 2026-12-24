import 'package:anacan/features/home_mommy/widgets/development_tips_widget.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('development tip group follows the age (14 months is toddler, not the 6-month tips)', () {
    expect(developmentAgeGroup(0), 'newborn');
    expect(developmentAgeGroup(2), 'newborn');
    expect(developmentAgeGroup(3), 'infant');
    expect(developmentAgeGroup(5), 'infant');
    expect(developmentAgeGroup(6), 'older');
    expect(developmentAgeGroup(11), 'older');
    expect(developmentAgeGroup(12), 'toddler');
    expect(developmentAgeGroup(14), 'toddler');
    expect(developmentAgeGroup(23), 'toddler');
    expect(developmentAgeGroup(24), 'preschool');
    expect(developmentAgeGroup(40), 'preschool');
  });
}
