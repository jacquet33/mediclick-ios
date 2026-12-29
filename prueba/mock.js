// Servidor simulado con datos ficticios, con el mismo formato que produccion (login: user_id, sin id)
const http=require('http');const M='11111111-1111-4111-8111-111111111111',O='22222222-2222-4222-8222-222222222222';
const b=(o)=>Buffer.from(JSON.stringify(o)).toString('base64url');const tok=`${b({alg:'HS256'})}.${b({sub:M,email:'demo@demo.com',userType:'doctor'})}.x`;
const pad=(n)=>String(n).padStart(2,'0');const dia=(k)=>{const d=new Date(Date.now()+k*864e5);return `${d.getFullYear()}-${pad(d.getMonth()+1)}-${pad(d.getDate())}`};
const pid=(i)=>`33333333-3333-4333-8333-3333333333${pad(i)}`;
const pac=[...Array(13)].map((_,i)=>({id:pid(i),organization_id:O,first_name:'Paciente',last_name:'Ficticio'+i,dni:'9900000'+i,date_of_birth:'1980-05-10T03:00:00.000Z',gender:'not_specified',phone:null,email:null,allergies:null,chronic_conditions:null,insurance_provider:'X',insurance_number:null,cuil:null,is_active:true}));
const tur=[0,0,1,1,1,1,1,15,22].map((k,i)=>({id:`44444444-4444-4444-8444-4444444444${pad(i)}`,patient_id:pid(i),date:dia(k),start_time:`${pad(8+i)}:00:00`,end_time:`${pad(8+i)}:30:00`,status:'confirmed',reason:null,notes:null,is_first_visit:false,patient_name:'Paciente Ficticio'+i,patient_phone:null,insurance_provider:'X',insurance_plan:null}));
http.createServer((q,r)=>{const u=new URL(q.url,'http://x');console.log(q.method,u.pathname,u.search);const J=(o,s=200)=>{r.writeHead(s,{'content-type':'application/json'});r.end(JSON.stringify(o))};
if(u.pathname.endsWith('/auth/login'))return J({accessToken:tok,refreshToken:'r',userType:'doctor',doctor:{user_id:M,email:'demo@demo.com',first_name:'Demo',last_name:'Medica',user_type:'doctor'},organizations:[{org_id:O,org_doctor_id:M,org_name:'Consultorio demo',org_type:'individual',role:'owner'}]});
if(u.pathname.endsWith('/app/acceso'))return J({permitido:true});
if(u.pathname.endsWith('/patients'))return J({data:pac,total:13,page:1,limit:100});
if(u.pathname.endsWith('/appointments'))return u.searchParams.get('from')?J(tur):J({appointments:tur.filter(t=>t.date===u.searchParams.get('date'))});
if(u.pathname.endsWith('/unread-count'))return J({unread:0});J({message:'no'},404)}).listen(3977);
