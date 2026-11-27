
/*
 * 
 * Ini cek selisih per baris
 * 
 */
SELECT c.Id AS ClaimID, cbr.ReservedAmount, cbm.AmountSigned
FROM dbo.CampaignBudgetMovement cbm
JOIN dbo.Claim c ON c.Id = cbm.SourceRefID AND c.CampaignID = cbm.CampaignID
JOIN dbo.CampaignBudgetReservation cbr
    ON cbr.SourceRefID = c.Id AND cbr.CampaignID = c.CampaignID
WHERE cbm.SourceRefType = 'Claim' AND cbr.SourceType = 'Claim'
  AND cbm.TransactionTypeID = 4 AND ISNULL(cbm.IsReversed, 0) = 0
  AND cbm.AmountSigned <> cbr.ReservedAmount;

/*
 * 0 = Belum ada
 * 1 = Sudah ada
 * NOTE: Wajar kalau klaim reguler belum punya movement dan jurnal sebelum approval final. Vendor claim (5) bisa punya movement saja sejak submit.
 */
SELECT c.Id AS ClaimID, c.ClaimNumber, c.CampaignID,
       c.ClaimSourceTypeID, c.ClaimStatus,
       CASE WHEN r.SourceRefID IS NULL THEN 0 ELSE 1 END AS AdaReservasi,
       CASE WHEN m.SourceRefID IS NULL THEN 0 ELSE 1 END AS AdaMovement,
       CASE WHEN j.SourceRefID IS NULL THEN 0 ELSE 1 END AS AdaJurnal,
       CASE WHEN pm.SourceRefID IS NULL THEN 0 ELSE 1 END AS AdaParticipantMovement
FROM dbo.Claim c
LEFT JOIN (
    SELECT DISTINCT SourceRefID, CampaignID
    FROM dbo.CampaignBudgetReservation
    WHERE SourceType = 'Claim'
) r ON r.SourceRefID = c.Id AND r.CampaignID = c.CampaignID
LEFT JOIN (
    SELECT DISTINCT SourceRefID, CampaignID
    FROM dbo.CampaignBudgetMovement
    WHERE SourceRefType = 'Claim' AND TransactionTypeID = 4
) m ON m.SourceRefID = c.Id AND m.CampaignID = c.CampaignID
LEFT JOIN (
    SELECT DISTINCT SourceRefID, CampaignID
    FROM dbo.MovementJournal
    WHERE SourceRefType = 'Claim' AND TransactionTypeID = 4
      AND MovementScope = 'CAMPAIGN'
) j ON j.SourceRefID = c.Id AND j.CampaignID = c.CampaignID
LEFT JOIN (
    SELECT DISTINCT SourceRefID, CampaignID
    FROM dbo.CampaignParticipantBudgetMovement
    WHERE SourceRefType = 'Claim' AND TransactionTypeID = 4
) pm ON pm.SourceRefID = c.Id AND pm.CampaignID = c.CampaignID
WHERE r.SourceRefID IS NULL OR m.SourceRefID IS NULL OR j.SourceRefID IS null OR pm.SourceRefID IS NULL; 