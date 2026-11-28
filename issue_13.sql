
DECLARE @IsCBRPAmountEqualCBR bit = 0;
-- NULL = tampilkan seluruh data
-- 1    = hanya total participant yang sama dengan parent
-- 0    = hanya total participant yang berbeda dari parent

;WITH Compared AS
(
    SELECT
        cbr.Id,
        cbr.ReservationStatus,

        CAST(cbr.ReservedAmount AS decimal(38,2))
            AS CBRReservedAmount,

        cbrp.CampaignID,

        COUNT_BIG(*) AS CBRPRowCount,

        SUM(CAST(cbrp.ReservedAmount AS decimal(38,2)))
            AS CBRPReservedAmount,

        CAST
        (
            CASE
                WHEN ABS
                     (
                         SUM
                         (
                             CAST
                             (
                                 cbrp.ReservedAmount
                                 AS decimal(38,2)
                             )
                         )
                         - CAST
                           (
                               cbr.ReservedAmount
                               AS decimal(38,2)
                           )
                     ) <= 0.01
                THEN 1
                ELSE 0
            END
            AS bit
        ) AS IsCBRPAmountEqualCBR

    FROM dbo.CampaignBudgetReservationParticipant AS cbrp
    INNER JOIN dbo.CampaignBudgetReservation AS cbr
        ON cbr.Id = cbrp.ReservationID

    GROUP BY
        cbr.Id,
        cbr.ReservationStatus,
        cbr.ReservedAmount,
        cbrp.CampaignID
)
SELECT
    x.Id,
    x.ReservationStatus,
    x.CBRReservedAmount,
    x.CampaignID,
    x.CBRPRowCount,
    x.CBRPReservedAmount,
    x.IsCBRPAmountEqualCBR
FROM Compared AS x
WHERE
    @IsCBRPAmountEqualCBR IS NULL
    OR x.IsCBRPAmountEqualCBR = @IsCBRPAmountEqualCBR
ORDER BY
    x.CampaignID,
    x.Id;