update record_invoices x set branch_id = c.branch_id
from customer_waters c
where c.id = x.customer_water_id
  and c.registration_number in ('AR00C-02552','AR00C-00036','AR00C-02038','AR00C-02550')
  and c.branch_id is not null and x.branch_id is distinct from c.branch_id;

update credit_notes x set branch_id = c.branch_id
from customer_waters c
where c.id = x.customer_water_id
  and c.registration_number in ('AR00C-02552','AR00C-00036','AR00C-02038','AR00C-02550')
  and c.branch_id is not null and x.branch_id is distinct from c.branch_id;

update customer_waters set sub_district = 'ไม้ขาว'
where registration_number = 'AR00C-02550' and sub_district = 'สาคู';