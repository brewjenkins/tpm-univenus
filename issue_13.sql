select * from CampaignBudgetReservation cbr ;

-- 11 active, 28 consumed, 29 released


select
    cbr.ReservedAmount AS cbr_RA,
    cbrp.ReservedAmount AS cbrp_RA,
	cbr.ReservedAmount + cbrp.ReservedAmount AS total_RA,
	cbr.ReservedAmount - cbrp.ReservedAmount AS selisih,
	case
       when cbr.ReservedAmount = cbrp.ReservedAmount then 'true' else 'false'
    end as kesamaan, *
from CampaignBudgetReservation cbr
join CampaignBudgetReservationParticipant cbrp
    ON cbrp.ReservationID = cbr.Id
inner join claim c on c.id = cbr.SourceRefID
where cbr.SourceType = 'Claim'
--and cbr.ReservedAmount = cbrp.ReservedAmount; -- TRUE

-- FALSE 
  and (
      cbr.ReservedAmount <> cbrp.ReservedAmount
      OR cbr.ReservedAmount IS NULL
      OR cbrp.ReservedAmount IS NULL
  );