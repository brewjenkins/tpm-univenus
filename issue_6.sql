USE [tpm_core_prod];
SET NOCOUNT ON;

DECLARE @ClaimID int = NULL;                 -- NULL = seluruh Claim
DECLARE @ClaimSourceTypeID int = NULL;       -- NULL = seluruh source
DECLARE @CampaignID int = NULL;              -- NULL = seluruh campaign
DECLARE @ClaimNumber nvarchar(100) = NULL;   -- Contoh: '26051%'
DECLARE @ClaimStatus int = NULL;
DECLARE @ClaimVerificationStatus int = NULL;
DECLARE @ReservationStatus int = 28;       -- 11 ACTIVE, 28 CONSUMED, 29 RELEASED
DECLARE @IsMovementGreaterThanZero bit = 0;
-- NULL = seluruh data
-- 1    = BudgetMovement > 0
-- 0    = BudgetMovement <= 0
-- BudgetMovement NULL diperlakukan sebagai 0.
DECLARE @IsJournalGreaterThanZero bit = NULL;
-- NULL = seluruh data
-- 1    = Journal > 0
-- 0    = Journal <= 0
-- Journal NULL diperlakukan sebagai 0.
DECLARE @IsGrossEqualMovement varchar(5) = NULL;
-- NULL    = seluruh data
-- 'True'  = gross Claim dan movement tersedia serta sama
-- 'False' = gross Claim dan movement tersedia tetapi berbeda
-- Movement yang tidak ada tidak dianggap True maupun False.
DECLARE @AmountTolerance decimal(38,2) = 0.01;

IF @IsGrossEqualMovement IS NOT NULL
   AND LOWER(LTRIM(RTRIM(@IsGrossEqualMovement))) NOT IN ('true', 'false')
BEGIN
    THROW 50001,
        '@IsGrossEqualMovement harus diisi True, False, atau NULL.',
        1;
END;

;WITH ClaimReservationRanked AS
(
    SELECT
        r.Id AS ReservationID,
        r.SourceRefID AS ClaimID,
        r.ReservationStatus,
        CAST(r.ReservedAmount AS decimal(38,2)) AS BudgetReservation,
        r.ReservedAt,
        r.CorrelationID,
        ROW_NUMBER() OVER
        (
            PARTITION BY r.SourceRefID
            ORDER BY
                COALESCE
                (
                    r.UpdatedAt,
                    r.ConsumedAt,
                    r.ReleasedAt,
                    r.ReservedAt,
                    r.CreatedAt
                ) DESC,
                r.Id DESC
        ) AS RowSequence
    FROM dbo.CampaignBudgetReservation AS r
    WHERE r.SourceType = 'Claim'
),
ClaimReservation AS
(
    SELECT
        ReservationID,
        ClaimID,
        ReservationStatus,
        BudgetReservation,
        ReservedAt,
        CorrelationID
    FROM ClaimReservationRanked
    WHERE RowSequence = 1
),
ClaimMovement AS
(
    SELECT
        m.SourceRefID AS ClaimID,
        COUNT_BIG(*) AS MovementRows,
        SUM(CAST(m.AmountSigned AS decimal(38,2))) AS BudgetMovement,
        MIN(m.MovementDate) AS FirstMovementDate,
        MAX(m.MovementDate) AS LastMovementDate,
        MAX(m.CorrelationID) AS CorrelationID
    FROM dbo.CampaignBudgetMovement AS m
    WHERE m.TransactionTypeID = 4
      AND m.SourceRefType = 'Claim'
      AND ISNULL(m.IsReversed, 0) = 0
      AND m.ReversalOfID IS NULL
    GROUP BY m.SourceRefID
),
ClaimJournal AS
(
    SELECT
        j.SourceRefID AS ClaimID,
        COUNT_BIG(*) AS JournalRows,
        SUM(CAST(j.AmountSigned AS decimal(38,2))) AS Journal,
        MIN(j.CreatedAt) AS FirstJournalDate,
        MAX(j.CreatedAt) AS LastJournalDate,
        MAX(j.CorrelationID) AS CorrelationID
    FROM dbo.MovementJournal AS j
    WHERE j.TransactionTypeID = 4
      AND j.SourceRefType = 'Claim'
      AND j.ReversalOfID IS NULL
    GROUP BY j.SourceRefID
),
Compared AS
(
    SELECT
        cl.Id AS ClaimID,
        cl.CampaignID,
        cl.ClaimSourceTypeID,
        cl.ClaimNumber,
        cl.ClaimerClaimNumber,
        cl.ClaimDate,
        cl.ZoneID,
        cl.ClaimerDistributorID,
        cl.ClaimerDepoID,
        cl.TotalAmountDPP,
        cl.TotalAmountAfterTax,
        cl.TotalTransactionAmount,
        cl.ClaimStatus,
        cl.ClaimVerificationStatus,
        cl.HardcopyStatus,
        cl.IsActive,
        cl.CreatedBy,
        cl.CreatedAt,
        cl.UpdatedBy,
        cl.UpdatedAt,

        COALESCE(cl.ReservationID, r.ReservationID) AS ReservationID,
        r.ReservationStatus,
        r.BudgetReservation,
        m.MovementRows,
        m.BudgetMovement,
        j.JournalRows,
        j.Journal,

        COALESCE
        (
            cl.CorrelationID,
            r.CorrelationID,
            m.CorrelationID,
            j.CorrelationID
        ) AS CorrelationID,

        CASE
            WHEN cl.TotalTransactionAmount IS NULL
              OR m.BudgetMovement IS NULL THEN NULL
            WHEN ABS
                 (
                     CAST(cl.TotalTransactionAmount AS decimal(38,2))
                     - m.BudgetMovement
                 ) <= @AmountTolerance THEN 'True'
            ELSE 'False'
        END AS IsGrossEqualMovement,

        r.ReservedAt,
        m.FirstMovementDate,
        m.LastMovementDate,
        j.FirstJournalDate,
        j.LastJournalDate
    FROM dbo.Claim AS cl
    LEFT JOIN ClaimReservation AS r ON r.ClaimID = cl.Id
    LEFT JOIN ClaimMovement AS m ON m.ClaimID = cl.Id
    LEFT JOIN ClaimJournal AS j ON j.ClaimID = cl.Id
    WHERE (@ClaimID IS NULL OR cl.Id = @ClaimID)
      AND (@ClaimSourceTypeID IS NULL OR cl.ClaimSourceTypeID = @ClaimSourceTypeID)
      AND (@CampaignID IS NULL OR cl.CampaignID = @CampaignID)
      AND (@ClaimNumber IS NULL OR cl.ClaimNumber LIKE @ClaimNumber)
      AND (@ClaimStatus IS NULL OR cl.ClaimStatus = @ClaimStatus)
      AND
      (
          @ClaimVerificationStatus IS NULL
          OR cl.ClaimVerificationStatus = @ClaimVerificationStatus
      )
      AND (@ReservationStatus IS NULL OR r.ReservationStatus = @ReservationStatus)
)
SELECT
    x.ClaimID,
    x.CampaignID,
    x.ClaimSourceTypeID,
    x.ClaimNumber,
    x.ClaimerClaimNumber,
    x.ClaimDate,
    x.ZoneID,
    x.ClaimerDistributorID,
    x.ClaimerDepoID,
    x.TotalAmountDPP,
    x.TotalAmountAfterTax,
    x.TotalTransactionAmount,
    x.ClaimStatus,
    x.ClaimVerificationStatus,
    x.HardcopyStatus,
    x.IsActive,
    x.ReservationID,
    x.ReservationStatus,
    x.BudgetReservation,
    x.MovementRows,
    x.BudgetMovement,
    x.IsGrossEqualMovement,
    x.JournalRows,
    x.Journal,
    x.CorrelationID,
    x.CreatedBy,
    x.CreatedAt,
    x.UpdatedBy,
    x.UpdatedAt,
    x.ReservedAt,
    x.FirstMovementDate,
    x.LastMovementDate,
    x.FirstJournalDate,
    x.LastJournalDate
FROM Compared AS x
WHERE
    (
        @IsMovementGreaterThanZero IS NULL
        OR
        (
            @IsMovementGreaterThanZero = 1
            AND COALESCE(x.BudgetMovement, 0) > 0
        )
        OR
        (
            @IsMovementGreaterThanZero = 0
            AND COALESCE(x.BudgetMovement, 0) <= 0
        )
    )
AND
    (
        @IsJournalGreaterThanZero IS NULL
        OR
        (
            @IsJournalGreaterThanZero = 1
            AND COALESCE(x.Journal, 0) > 0
        )
        OR
        (
            @IsJournalGreaterThanZero = 0
            AND COALESCE(x.Journal, 0) <= 0
        )
    )
AND
    (
        @IsGrossEqualMovement IS NULL
        OR
        (
            LOWER(LTRIM(RTRIM(@IsGrossEqualMovement))) = 'true'
            AND x.IsGrossEqualMovement = 'True'
        )
        OR
        (
            LOWER(LTRIM(RTRIM(@IsGrossEqualMovement))) = 'false'
            AND x.IsGrossEqualMovement = 'False'
        )
    )
ORDER BY
    x.ClaimDate,
    x.CreatedAt,
    x.ClaimID;
