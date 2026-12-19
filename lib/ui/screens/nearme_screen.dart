import 'package:flutter/material.dart';
import 'package:mmb_app/ui/screens/widget/comming_soon.dart';

class NearMeScreen extends StatefulWidget {
  const NearMeScreen({super.key});

  @override
  State<NearMeScreen> createState() => _NearMeScreenState();
}

class _NearMeScreenState extends State<NearMeScreen> {
  @override
  Widget build(BuildContext context) {
    return const ComingSoonView(
      showProfile: true, // back icon-ku badhila profile icon
      title: 'NEAR ME',
      heading: 'Find businesses right around you',
      subtitle:
      'See businesses registered on make my brand near your location, '
          'and get discovered by people nearby.',
      points: [
        'Browse nearby businesses by category',
        'See their offers, photos and contact details',
        'Business owners get found by customers close by',
      ],
    );

    // Pazhaya Lottie "Coming soon" screen (hide pannirukken):
    // import 'package:lottie/lottie.dart';
    // return Scaffold(
    //   body: SafeArea(
    //     child: Column(
    //       mainAxisAlignment: MainAxisAlignment.center,
    //       crossAxisAlignment: CrossAxisAlignment.center,
    //       children: [
    //         Lottie.asset('assets/lottie/Coming Soon Dark Background.json'),
    //       ],
    //     ),
    //   ),
    // );
  }
}