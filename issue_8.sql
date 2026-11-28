USE [tpm_core_prod];
SET NOCOUNT ON;

-- 0 = seluruh data
-- 1 = hanya Claim yang aktif
DECLARE @OnlyActive bit = 0;

;WITH ClaimData AS
(
    SELECT
        c.*,
        COUNT_BIG(*) OVER
        (
            PARTITION BY c.ClaimNumber
        ) AS DuplicateCount
    FROM dbo.Claim AS c
    WHERE c.ClaimNumber IS NOT NULL
      AND LTRIM(RTRIM(c.ClaimNumber)) <> ''
      AND
      (
          @OnlyActive = 0
          OR c.IsActive = 1
      )
)
SELECT *
FROM ClaimData
WHERE DuplicateCount > 1
ORDER BY
    ClaimNumber,
    Id;