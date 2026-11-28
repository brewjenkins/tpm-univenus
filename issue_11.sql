USE [tpm_core_prod];
SET NOCOUNT ON;

DECLARE @ClaimID int = NULL;    -- Contoh: 565; NULL = seluruh Claim
DECLARE @CampaignID int = NULL; -- NULL = seluruh campaign

DECLARE @IsAmountEqual varchar(5) = NULL;
-- NULL    = seluruh data
-- 'True'  = kedua movement ada dan nilainya sama
-- 'False' = nilainya berbeda atau hanya salah satu movement yang tersedia
-- Jika kedua amount NULL, hasil perbandingan tetap NULL.

DECLARE @AmountTolerance decimal(38,2) = 0.01;

IF @IsAmountEqual IS NOT NULL
   AND LOWER(LTRIM(RTRIM(@IsAmountEqual))) NOT IN ('true', 'false')
BEGIN
    THROW 50001,
        '@IsAmountEqual harus diisi True, False, atau NULL.',
        1;
END;

;WITH CampaignMovement AS
(
    SELECT
        m.ID,
        m.CampaignID,
        m.TransactionTypeID,
        CAST(m.AmountSigned AS decimal(38,2)) AS AmountSigned,
        m.SourceRefType,
        m.SourceRefID
    FROM dbo.CampaignBudgetMovement AS m
    WHERE m.TransactionTypeID = 4
      AND m.SourceRefType = 'Claim'
      AND ISNULL(m.IsReversed, 0) = 0
      AND m.ReversalOfID IS NULL
),
ParticipantMovement AS
(
    SELECT
        p.CampaignID,
        p.TransactionTypeID,
        p.SourceRefType,
        p.SourceRefID AS ClaimID,
        SUM(CAST(p.AmountSigned AS decimal(38,2))) AS ParticipantAmountSigned
    FROM dbo.CampaignParticipantBudgetMovement AS p
    WHERE p.TransactionTypeID = 4
      AND p.SourceRefType = 'Claim'
      AND ISNULL(p.IsReversed, 0) = 0
      AND p.ReversalOfID IS NULL
    GROUP BY
        p.CampaignID,
        p.TransactionTypeID,
        p.SourceRefType,
        p.SourceRefID
),
Compared AS
(
    SELECT
        m.ID AS Id,
        COALESCE(m.CampaignID, p.CampaignID) AS CampaignID,
        COALESCE(m.TransactionTypeID, p.TransactionTypeID) AS TransactionTypeID,
        m.AmountSigned,
        COALESCE(m.SourceRefType, p.SourceRefType) AS SourceRefType,
        COALESCE(m.SourceRefID, p.ClaimID) AS SourceRefID,
        p.ParticipantAmountSigned,
        CASE
            WHEN m.AmountSigned IS NULL
             AND p.ParticipantAmountSigned IS NULL THEN NULL
            WHEN m.AmountSigned IS NULL
              OR p.ParticipantAmountSigned IS NULL THEN 'False'
            WHEN ABS
                 (
                     p.ParticipantAmountSigned
                     - m.AmountSigned
                 ) <= @AmountTolerance THEN 'True'
            ELSE 'False'
        END AS IsAmountEqual
    FROM CampaignMovement AS m
    FULL OUTER JOIN ParticipantMovement AS p
      ON p.CampaignID = m.CampaignID
     AND p.TransactionTypeID = m.TransactionTypeID
     AND p.SourceRefType = m.SourceRefType
     AND p.ClaimID = m.SourceRefID
    WHERE (@ClaimID IS NULL OR COALESCE(m.SourceRefID, p.ClaimID) = @ClaimID)
      AND (@CampaignID IS NULL OR COALESCE(m.CampaignID, p.CampaignID) = @CampaignID)
)
SELECT
    x.Id,
    x.CampaignID,
    x.TransactionTypeID,
    x.AmountSigned as CBMAmountSigned,
    x.SourceRefType,
    x.SourceRefID,
    x.ParticipantAmountSigned AS CPBMAmountSigned,
    x.IsAmountEqual
FROM Compared AS x
WHERE
    @IsAmountEqual IS NULL
    OR
    (
        LOWER(LTRIM(RTRIM(@IsAmountEqual))) = 'true'
        AND x.ParticipantAmountSigned IS NOT NULL
        AND ABS(x.ParticipantAmountSigned - x.AmountSigned) <= @AmountTolerance
    )
    OR
    (
        LOWER(LTRIM(RTRIM(@IsAmountEqual))) = 'false'
        AND
        (
            (x.ParticipantAmountSigned IS NULL AND x.AmountSigned IS NOT NULL)
            OR
            (x.ParticipantAmountSigned IS NOT NULL AND x.AmountSigned IS NULL)
            OR
            (
                x.ParticipantAmountSigned IS NOT NULL
                AND x.AmountSigned IS NOT NULL
                AND ABS(x.ParticipantAmountSigned - x.AmountSigned) > @AmountTolerance
            )
        )
    )
ORDER BY
    x.CampaignID,
    x.SourceRefID,
    x.Id;
