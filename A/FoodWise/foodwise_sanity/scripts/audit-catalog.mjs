import {createClient} from '@sanity/client'
import {writeFile} from 'node:fs/promises'
import process from 'node:process'
import console from 'node:console'
const client=createClient({projectId:'qc02mkxm',dataset:'production',apiVersion:'2025-02-19',useCdn:false,timeout:20000,maxRetries:0})
const rows=await client.fetch('*[_type=="foodItem" && !(_id in path("drafts.**"))]{_id,name,price,demoSeed,ingredients,mealTimes,servingHours,lastVerifiedAt,priceSource,photoSource,photoPermission,"hasImage":defined(image.asset),allergenInfoProvided,"business":business->name,"category":category->name}')
const findings=rows.map(r=>({id:r._id,name:r.name,demo:!!r.demoSeed || /^Demo /.test(r.name??''),missing:[
  ...(!r.hasImage?['actual food photo']:[]),...(!r.photoSource || !r.photoPermission?['photo source/permission']:[]),
  ...(!r.ingredients?.trim()?['ingredients']:[]),...(!r.mealTimes?.length || !r.servingHours?['seller serving times']:[]),
  ...(!r.lastVerifiedAt || !r.priceSource?['price verification evidence']:[]),
  ...(!r.allergenInfoProvided?['seller ingredient/allergen confirmation']:[]),
  ...(!r.business || !r.category?['linked business/category']:[]),
  ...(typeof r.price!=='number' || !Number.isFinite(r.price) || r.price<0?['valid price']:[]),
]}))
const report={auditDate:new Date().toISOString(),readOnly:true,total:rows.length,demo:findings.filter(r=>r.demo).length,findings}
const path=process.argv[2]
if(path)await writeFile(path,JSON.stringify(report,null,2))
console.log(JSON.stringify({total:report.total,demo:report.demo,withMissingFields:findings.filter(r=>r.missing.length).length}))
