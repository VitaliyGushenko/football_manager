part of 'transfers_screen.dart';

class _MarketRow extends StatelessWidget {
  const _MarketRow({
    super.key,
    required this.player,
    required this.ps,
    required this.club,
    required this.selected,
    required this.onTap,
  });

  final Player player;
  final PlayerState ps;
  final Club? club;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final phone = usePhoneLayout(context);
    final posColor = positionColor(player.primaryPosition);
    final clubText = ps.clubId == null ? ArbStrings.ui_737 : (club?.shortName ?? '—');
    return Padding(
      padding: EdgeInsets.only(bottom: phone ? 4 : 2),
      child: Material(
        color: selected ? AppColors.accent.withValues(alpha: 0.10) : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: 4, vertical: phone ? 7 : 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: selected ? AppColors.accent.withValues(alpha: 0.45) : Colors.transparent),
            ),
            child: Row(
              children: [
                Container(
                  width: phone ? 32 : 28,
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: posColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    positionLabel(player.primaryPosition),
                    style: TextStyle(fontSize: phone ? 9.5 : 8, fontWeight: FontWeight.w800, color: posColor),
                  ),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    player.shortName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: phone ? 13 : 11.5,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w700,
                      color: selected ? AppColors.accent : AppColors.text,
                    ),
                  ),
                ),
                SizedBox(
                  width: phone ? 62 : 78,
                  child: Text(
                    clubText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: phone ? 10.5 : 9.5,
                      color: ps.clubId == null ? AppColors.teal : AppColors.textMuted,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                RatingBadge(value: player.overall, size: phone ? 27 : 24),
                const SizedBox(width: 4),
                SizedBox(
                  width: phone ? 45 : 44,
                  child: Text(
                    formatEuro(ps.marketValueEur),
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: phone ? 10.5 : 9.5, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SquadRow extends StatelessWidget {
  const _SquadRow({
    required this.player,
    required this.ps,
    required this.hasOffers,
    required this.selected,
    required this.onTap,
  });

  final Player player;
  final PlayerState ps;
  final bool hasOffers;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final phone = usePhoneLayout(context);
    final posColor = positionColor(player.primaryPosition);
    return Padding(
      padding: EdgeInsets.only(bottom: phone ? 4 : 2),
      child: Material(
        color: selected ? AppColors.accent.withValues(alpha: 0.10) : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: 4, vertical: phone ? 7 : 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: selected ? AppColors.accent.withValues(alpha: 0.45) : Colors.transparent),
            ),
            child: Row(
              children: [
                Container(
                  width: phone ? 32 : 28,
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: posColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    positionLabel(player.primaryPosition),
                    style: TextStyle(fontSize: phone ? 9.5 : 8, fontWeight: FontWeight.w800, color: posColor),
                  ),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    player.shortName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: phone ? 13 : 11.5,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w700,
                      color: selected ? AppColors.accent : AppColors.text,
                    ),
                  ),
                ),
                SizedBox(
                  width: phone ? 30 : 30,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (ps.loanParentClubId != null)
                        _MiniTag(text: ArbStrings.ui_738, color: AppColors.info)
                      else if (hasOffers)
                        _MiniTag(text: '!', color: AppColors.accent)
                      else if ((ps.injuryWeeks > 0) || (ps.suspensionMatches > 0))
                        _MiniTag(text: '+', color: AppColors.danger),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                RatingBadge(value: player.overall, size: phone ? 27 : 24),
                const SizedBox(width: 4),
                SizedBox(
                  width: phone ? 45 : 44,
                  child: Text(
                    formatEuro(ps.marketValueEur),
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: phone ? 10.5 : 9.5, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OfferCard extends StatelessWidget {
  const _OfferCard({
    required this.offer,
    required this.data,
    required this.career,
    required this.onAccept,
    required this.onReject,
    required this.onNegotiate,
  });

  final TransferOffer offer;
  final GameData data;
  final CareerState career;
  final VoidCallback onAccept;
  final VoidCallback onReject;
  final VoidCallback onNegotiate;

  @override
  Widget build(BuildContext context) {
    final phone = usePhoneLayout(context);
    final player = data.playerById(offer.playerId);
    final buyer = data.clubById(offer.fromClubId);
    final ps = career.playerState(offer.playerId);
    final incoming = offer.incomingPlayerId == null ? null : data.playerById(offer.incomingPlayerId!);
    final swapCashText = offer.cashAdjustmentEur > 0
        ? ArbStrings.ui_1129((formatEuro(offer.cashAdjustmentEur)))
        : (offer.cashAdjustmentEur < 0
            ? ArbStrings.ui_1130((formatEuro(-offer.cashAdjustmentEur)))
            : ArbStrings.ui_739);
    final badge = buyer == null
        ? null
        : ClubBadge(
            asset: buyer.badgeAsset,
            name: buyer.name,
            primary: colorFromHex(buyer.colors.primary),
            secondary: colorFromHex(buyer.colors.secondary),
            size: 32,
          );
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                player?.shortName ?? ArbStrings.ui_531,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
              ),
            ),
            const SizedBox(width: 6),
            _MiniTag(
              text: offer.isSwap ? ArbStrings.ui_740 : (offer.isLoan ? ArbStrings.ui_741 : ArbStrings.ui_742),
              color: offer.isSwap
                  ? AppColors.info
                  : (offer.isLoan ? AppColors.info : AppColors.accent),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          offer.isSwap
              ? ArbStrings.ui_1131((buyer?.name ?? ArbStrings.ui_177), (incoming?.shortName ?? ArbStrings.ui_1240), (swapCashText), (player?.shortName ?? ArbStrings.ui_1240))
              : offer.isLoan
                  ? ArbStrings.ui_1132((buyer?.name ?? ArbStrings.ui_177), (offer.loanWageSharePct))
                  : ArbStrings.ui_1133((buyer?.name ?? ArbStrings.ui_177), (formatEuro(offer.feeEur)), (formatWage(offer.wageEur)), (offer.years)),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 10.5, color: AppColors.textMuted, height: 1.25),
        ),
        const SizedBox(height: 1),
        Text(
          ArbStrings.ui_1134((formatDateRu(offer.expiresDate)), (squadRoleLabelsRu[offer.rolePromise] ?? offer.rolePromise), (ps != null && !offer.isLoan && !offer.isSwap ? ArbStrings.ui_1241((formatWage(ps.weeklyWageEur))) : '')),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 9.5, color: AppColors.textDim),
        ),
      ],
    );
    final acceptButton = SizedBox(
      height: phone ? 36 : 30,
      child: FilledButton(
        onPressed: onAccept,
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          minimumSize: Size(0, phone ? 36 : 30),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
        ),
        child: const Text(ArbStrings.ui_743),
      ),
    );
    final rejectButton = SizedBox(
      height: phone ? 36 : 30,
      child: OutlinedButton(
        onPressed: onReject,
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          minimumSize: Size(0, phone ? 36 : 30),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
        ),
        child: const Text(ArbStrings.ui_256),
      ),
    );
    final negotiateButton = SizedBox(
      height: phone ? 36 : 30,
      child: OutlinedButton(
        key: ValueKey('offer-negotiate-${offer.id}'),
        onPressed: onNegotiate,
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          minimumSize: Size(0, phone ? 36 : 30),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
        ),
        child: const Text(ArbStrings.transferNegotiate),
      ),
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: phone
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (badge != null) ...[badge, const SizedBox(width: 9)],
                    Expanded(child: info),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 6,
                  runSpacing: 5,
                  children: [acceptButton, negotiateButton, rejectButton],
                ),
              ],
            )
          : Row(
              children: [
                if (badge != null) ...[badge, const SizedBox(width: 9)],
                Expanded(child: info),
                const SizedBox(width: 8),
                acceptButton,
                const SizedBox(width: 5),
                negotiateButton,
                const SizedBox(width: 5),
                rejectButton,
              ],
            ),
    );
  }
}

class _MiniTag extends StatelessWidget {
  const _MiniTag({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.clip,
        style: TextStyle(fontSize: 8, fontWeight: FontWeight.w900, color: color, letterSpacing: 0.3),
      ),
    );
  }
}

class _NoteBox extends StatelessWidget {
  const _NoteBox({super.key, required this.text, required this.color, required this.icon});

  final String text;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: color, height: 1.25),
            ),
          ),
        ],
      ),
    );
  }
}

class _MarketFilterResult {
  const _MarketFilterResult({
    this.minAge,
    this.maxAge,
    this.minOverall,
    this.maxOverall,
  });

  final int? minAge;
  final int? maxAge;
  final int? minOverall;
  final int? maxOverall;
}

class _MarketFilterDialog extends StatefulWidget {
  const _MarketFilterDialog({
    required this.minAge,
    required this.maxAge,
    required this.minOverall,
    required this.maxOverall,
  });

  final int? minAge;
  final int? maxAge;
  final int? minOverall;
  final int? maxOverall;

  @override
  State<_MarketFilterDialog> createState() => _MarketFilterDialogState();
}

class _MarketFilterDialogState extends State<_MarketFilterDialog> {
  late RangeValues _ageRange;
  late RangeValues _overallRange;

  @override
  void initState() {
    super.initState();
    final ageStart = (widget.minAge ?? _marketAgeFloor).clamp(_marketAgeFloor, _marketAgeCeil).toDouble();
    final ageEnd = (widget.maxAge ?? _marketAgeCeil).clamp(_marketAgeFloor, _marketAgeCeil).toDouble();
    _ageRange = RangeValues(min(ageStart, ageEnd), max(ageStart, ageEnd));
    final overallStart =
        (widget.minOverall ?? _marketOverallFloor).clamp(_marketOverallFloor, _marketOverallCeil).toDouble();
    final overallEnd = (widget.maxOverall ?? _marketOverallCeil)
        .clamp(_marketOverallFloor, _marketOverallCeil)
        .toDouble();
    _overallRange = RangeValues(min(overallStart, overallEnd), max(overallStart, overallEnd));
  }

  String _rangeText(RangeValues values, double floor, double ceil) {
    final minValue = values.start.round();
    final maxValue = values.end.round();
    if (minValue <= floor.round() && maxValue >= ceil.round()) {
      return ArbStrings.ui_1325;
    }
    return '$minValue–$maxValue';
  }

  void _apply() {
    final minAge = _ageRange.start.round();
    final maxAge = _ageRange.end.round();
    final minOverall = _overallRange.start.round();
    final maxOverall = _overallRange.end.round();
    Navigator.of(context).pop(
      _MarketFilterResult(
        minAge: minAge <= _marketAgeFloor ? null : minAge,
        maxAge: maxAge >= _marketAgeCeil ? null : maxAge,
        minOverall: minOverall <= _marketOverallFloor ? null : minOverall,
        maxOverall: maxOverall >= _marketOverallCeil ? null : maxOverall,
      ),
    );
  }

  Widget _sliderBlock({
    required Key sliderKey,
    required String label,
    required RangeValues values,
    required double floor,
    required double ceil,
    required ValueChanged<RangeValues> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
              ),
            ),
            Text(
              _rangeText(values, floor, ceil),
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.accent),
            ),
          ],
        ),
        RangeSlider(
          key: sliderKey,
          values: values,
          min: floor,
          max: ceil,
          divisions: (ceil - floor).round(),
          labels: RangeLabels('${values.start.round()}', '${values.end.round()}'),
          activeColor: AppColors.accent,
          inactiveColor: AppColors.border,
          onChanged: onChanged,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final phone = usePhoneLayout(context);
    return Dialog(
      key: const ValueKey('market-filter-dialog'),
      backgroundColor: AppColors.surface,
      insetPadding: EdgeInsets.symmetric(horizontal: phone ? 16 : 40, vertical: 16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: AppColors.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 430),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.tune_rounded, size: 17, color: AppColors.accent),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      ArbStrings.ui_1324,
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: ArbStrings.back,
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close_rounded, size: 18),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              _sliderBlock(
                sliderKey: const ValueKey('market-filter-age-slider'),
                label: ArbStrings.ui_755,
                values: _ageRange,
                floor: _marketAgeFloor.toDouble(),
                ceil: _marketAgeCeil.toDouble(),
                onChanged: (values) => setState(() => _ageRange = values),
              ),
              const SizedBox(height: 2),
              _sliderBlock(
                sliderKey: const ValueKey('market-filter-overall-slider'),
                label: ArbStrings.ui_700,
                values: _overallRange,
                floor: _marketOverallFloor.toDouble(),
                ceil: _marketOverallCeil.toDouble(),
                onChanged: (values) => setState(() => _overallRange = values),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  OutlinedButton(
                    key: const ValueKey('market-filter-reset'),
                    onPressed: () => Navigator.of(context).pop(const _MarketFilterResult()),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 34),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                    ),
                    child: const Text(ArbStrings.ui_1326),
                  ),
                  const Spacer(),
                  FilledButton(
                    key: const ValueKey('market-filter-apply'),
                    onPressed: _apply,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 34),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                    ),
                    child: const Text(ArbStrings.ui_287),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
