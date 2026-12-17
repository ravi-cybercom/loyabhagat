-- =============================================================================
-- M3 seed: India, its states and union territories, and Gujarat's districts.
-- Gujarati names are a first draft for the Sansthan to review; admins can
-- rename any place, and add districts for other states, from the app.
-- Runs only when the tree is empty, so it never touches edited data.
-- =============================================================================
do $$
declare
  v_india   uuid;
  v_gujarat uuid;
begin
  if exists (select 1 from core.geo_unit) then
    return;
  end if;

  insert into core.geo_unit (level_id, name, name_gu)
  values (1, 'India', 'ભારત')
  returning id into v_india;

  insert into core.geo_unit (parent_id, level_id, name, name_gu)
  select v_india, 2, v.name, v.name_gu
  from (values
    ('Andhra Pradesh', 'આંધ્ર પ્રદેશ'),
    ('Arunachal Pradesh', 'અરુણાચલ પ્રદેશ'),
    ('Assam', 'આસામ'),
    ('Bihar', 'બિહાર'),
    ('Chhattisgarh', 'છત્તીસગઢ'),
    ('Goa', 'ગોવા'),
    ('Gujarat', 'ગુજરાત'),
    ('Haryana', 'હરિયાણા'),
    ('Himachal Pradesh', 'હિમાચલ પ્રદેશ'),
    ('Jharkhand', 'ઝારખંડ'),
    ('Karnataka', 'કર્ણાટક'),
    ('Kerala', 'કેરળ'),
    ('Madhya Pradesh', 'મધ્ય પ્રદેશ'),
    ('Maharashtra', 'મહારાષ્ટ્ર'),
    ('Manipur', 'મણિપુર'),
    ('Meghalaya', 'મેઘાલય'),
    ('Mizoram', 'મિઝોરમ'),
    ('Nagaland', 'નાગાલેન્ડ'),
    ('Odisha', 'ઓડિશા'),
    ('Punjab', 'પંજાબ'),
    ('Rajasthan', 'રાજસ્થાન'),
    ('Sikkim', 'સિક્કિમ'),
    ('Tamil Nadu', 'તમિલનાડુ'),
    ('Telangana', 'તેલંગાણા'),
    ('Tripura', 'ત્રિપુરા'),
    ('Uttar Pradesh', 'ઉત્તર પ્રદેશ'),
    ('Uttarakhand', 'ઉત્તરાખંડ'),
    ('West Bengal', 'પશ્ચિમ બંગાળ'),
    -- Union territories
    ('Andaman and Nicobar Islands', 'આંદામાન અને નિકોબાર ટાપુઓ'),
    ('Chandigarh', 'ચંડીગઢ'),
    ('Dadra and Nagar Haveli and Daman and Diu', 'દાદરા અને નગર હવેલી અને દમણ અને દીવ'),
    ('Delhi', 'દિલ્હી'),
    ('Jammu and Kashmir', 'જમ્મુ અને કાશ્મીર'),
    ('Ladakh', 'લદ્દાખ'),
    ('Lakshadweep', 'લક્ષદ્વીપ'),
    ('Puducherry', 'પુડુચેરી')
  ) v(name, name_gu);

  select id into v_gujarat from core.geo_unit where parent_id = v_india and name = 'Gujarat';

  insert into core.geo_unit (parent_id, level_id, name, name_gu)
  select v_gujarat, 3, v.name, v.name_gu
  from (values
    ('Ahmedabad', 'અમદાવાદ'),
    ('Amreli', 'અમરેલી'),
    ('Anand', 'આણંદ'),
    ('Aravalli', 'અરવલ્લી'),
    ('Banaskantha', 'બનાસકાંઠા'),
    ('Bharuch', 'ભરૂચ'),
    ('Bhavnagar', 'ભાવનગર'),
    ('Botad', 'બોટાદ'),
    ('Chhota Udaipur', 'છોટા ઉદેપુર'),
    ('Dahod', 'દાહોદ'),
    ('Dang', 'ડાંગ'),
    ('Devbhoomi Dwarka', 'દેવભૂમિ દ્વારકા'),
    ('Gandhinagar', 'ગાંધીનગર'),
    ('Gir Somnath', 'ગીર સોમનાથ'),
    ('Jamnagar', 'જામનગર'),
    ('Junagadh', 'જૂનાગઢ'),
    ('Kheda', 'ખેડા'),
    ('Kutch', 'કચ્છ'),
    ('Mahisagar', 'મહીસાગર'),
    ('Mehsana', 'મહેસાણા'),
    ('Morbi', 'મોરબી'),
    ('Narmada', 'નર્મદા'),
    ('Navsari', 'નવસારી'),
    ('Panchmahal', 'પંચમહાલ'),
    ('Patan', 'પાટણ'),
    ('Porbandar', 'પોરબંદર'),
    ('Rajkot', 'રાજકોટ'),
    ('Sabarkantha', 'સાબરકાંઠા'),
    ('Surat', 'સુરત'),
    ('Surendranagar', 'સુરેન્દ્રનગર'),
    ('Tapi', 'તાપી'),
    ('Vadodara', 'વડોદરા'),
    ('Valsad', 'વલસાડ'),
    ('Vav-Tharad', 'વાવ-થરાદ')
  ) v(name, name_gu);
end;
$$;
