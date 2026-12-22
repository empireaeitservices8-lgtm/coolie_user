import 'package:cooli/utils/cooli_theme.dart';
import 'package:cooli/widgets/cooli_widgets.dart';
import 'package:flutter/material.dart';

class HelpSupportView extends StatelessWidget {
  static const String routeName = '/help-support';

  const HelpSupportView({super.key});

  static const _faqs = <({String question, String answer})>[
    (
      question: 'How do I track my order or consignment?',
      answer:
          'Go to Profile → My Orders or My Consignment and tap on any active booking to view live status and tracking updates.',
    ),
    (
      question: 'Can I change my default delivery address?',
      answer:
          'Open Profile → Addresses, tap the edit icon on any saved address, and toggle "Set as default address". Only one address stays default at a time.',
    ),
    (
      question: 'How do I add money to my Cooli Wallet?',
      answer:
          'Navigate to Profile → Wallet and tap "Add Money". Enter the amount and follow the payment steps to top up your balance.',
    ),
    (
      question: 'Are helpers mandatory when booking a consignment?',
      answer:
          'No. Helper requirements (Loading and Unloading) are optional—you can select one, both, or neither during booking.',
    ),
    (
      question: 'How do I update my profile details?',
      answer:
          'Open Profile → Settings → Edit Profile to update your email address or profile photo.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CooliColors.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: CooliColors.textDark,
            size: 20,
          ),
          onPressed: () => Navigator.maybePop(context),
        ),
        title: const Text(
          'Help & Support',
          style: TextStyle(
            color: CooliColors.textDark,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Support Header Banner
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: CooliColors.primaryGradient,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: CooliColors.primary.withValues(alpha: 0.25),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.support_agent_rounded,
                        color: Colors.white,
                        size: 30,
                      ),
                    ),
                    const SizedBox(width: 14),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'How can we help you?',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'Our support team is available 24/7 for your rides, orders, and shipments.',
                            style: TextStyle(
                              color: Color(0xFFE0E7FF),
                              fontSize: 12.5,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              const Text(
                'Contact Us',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: CooliColors.textDark,
                ),
              ),
              const SizedBox(height: 10),

              Row(
                children: [
                  Expanded(
                    child: _buildContactCard(
                      context,
                      icon: Icons.call_rounded,
                      color: const Color(0xFF059669),
                      bgColor: const Color(0xFFECFDF5),
                      title: 'Call Us',
                      subtitle: '1800-000-0000',
                      toastMsg: 'Support call coming soon',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _buildContactCard(
                      context,
                      icon: Icons.mail_outline_rounded,
                      color: const Color(0xFF2563EB),
                      bgColor: const Color(0xFFEFF6FF),
                      title: 'Email Us',
                      subtitle: 'support@coolie.app',
                      toastMsg: 'Email support coming soon',
                    ),
                  ),
                ],
              ),
              // const SizedBox(height: 10),
              // Container(
              //   decoration: BoxDecoration(
              //     color: Colors.white,
              //     borderRadius: BorderRadius.circular(16),
              //     border: Border.all(color: CooliColors.borderLight),
              //     boxShadow: CooliShadows.card,
              //   ),
              //   child: ListTile(
              //     leading: Container(
              //       padding: const EdgeInsets.all(10),
              //       decoration: BoxDecoration(
              //         color: CooliColors.primary.withValues(alpha: 0.1),
              //         borderRadius: BorderRadius.circular(12),
              //       ),
              //       child: const Icon(
              //         Icons.chat_bubble_outline_rounded,
              //         color: CooliColors.primary,
              //         size: 20,
              //       ),
              //     ),
              //     title: const Text(
              //       'Live Chat Support',
              //       style: TextStyle(
              //         fontSize: 14,
              //         fontWeight: FontWeight.w700,
              //         color: CooliColors.textDark,
              //       ),
              //     ),
              //     subtitle: const Text(
              //       'Average response time: under 5 mins',
              //       style: TextStyle(
              //         fontSize: 12,
              //         color: CooliColors.textMuted,
              //       ),
              //     ),
              //     trailing: const Icon(
              //       Icons.arrow_forward_ios_rounded,
              //       size: 14,
              //       color: CooliColors.textMuted,
              //     ),
              //     onTap: () => showCooliToast(
              //       context,
              //       message: 'Live chat support will be available soon',
              //       icon: Icons.info_outline_rounded,
              //       iconColor: CooliColors.primary,
              //     ),
              //   ),
              // ),

              const SizedBox(height: 22),

              const Text(
                'Frequently Asked Questions',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: CooliColors.textDark,
                ),
              ),
              const SizedBox(height: 10),

              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: CooliColors.borderLight),
                  boxShadow: CooliShadows.card,
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    for (int i = 0; i < _faqs.length; i++) ...[
                      if (i > 0)
                        const Divider(
                          height: 1,
                          indent: 16,
                          endIndent: 16,
                          color: CooliColors.borderLight,
                        ),
                      Theme(
                        data: Theme.of(context)
                            .copyWith(dividerColor: Colors.transparent),
                        child: ExpansionTile(
                          tilePadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 2,
                          ),
                          childrenPadding:
                              const EdgeInsets.fromLTRB(16, 0, 16, 14),
                          iconColor: CooliColors.primary,
                          collapsedIconColor: CooliColors.textMuted,
                          title: Text(
                            _faqs[i].question,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: CooliColors.textDark,
                            ),
                          ),
                          children: [
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                _faqs[i].answer,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: CooliColors.textMuted,
                                  height: 1.45,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildContactCard(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required Color bgColor,
    required String title,
    required String subtitle,
    required String toastMsg,
  }) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => showCooliToast(
          context,
          message: toastMsg,
          icon: Icons.info_outline_rounded,
          iconColor: color,
        ),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: CooliColors.borderLight),
            boxShadow: CooliShadows.card,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: color, size: 20),
              ),
              const SizedBox(height: 10),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: CooliColors.textDark,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: CooliColors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
