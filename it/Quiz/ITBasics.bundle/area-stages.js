// Each theme has five concepts. Keep the order aligned with the map and saved IDs.
function buildAreaStages(area,rows){
 return area.themes.map((theme,index)=>{
  const cards=rows.slice(index*5,index*5+5)
  function match(i,reverse){
   const [term,meaning,,,example]=cards[i]
   const choices=[0,1,3].map(offset=>cards[(i+offset)%cards.length][reverse?1:0])
   const prompt=reverse?term+'の説明はどれ？':meaning+'に当てはまるのはどれ？'
   return [prompt,choices,0,term+'は、'+meaning+'です。',example]
  }
  const parts=cards.map(([term,meaning,prompt,choices,summary,hint],i)=>{
   const [other,contrast]=cards[i===0?1:i-1]
   const steps=[
    [prompt,choices.split('|'),0,summary,hint],
    [term+'を覚えよう',summary,'intro'],
    match(i,true)
   ]
   if(i===3)steps.push(match(i,false))
   if(i===4)steps.push(match(0,false))
   return {title:theme.items[i],summary,diagram:[term,meaning,other,contrast],steps}
  })
  const titles=[theme.short+'の基礎',theme.short+'の応用',parts[2].summary]
  return stage(theme.short,theme.title,theme.short,titles,parts,match(4,false))
 })
}
