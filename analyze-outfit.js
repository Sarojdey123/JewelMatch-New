exports.handler = async (event) => {
  const headers = { 'Content-Type': 'application/json', 'Access-Control-Allow-Origin': '*' };
  if (event.httpMethod === 'OPTIONS') return { statusCode: 204, headers };
  if (event.httpMethod !== 'POST') return { statusCode: 405, headers, body: JSON.stringify({error:'POST only'}) };
  try {
    const { imageBase64, mimeType='image/jpeg' } = JSON.parse(event.body || '{}');
    if (!imageBase64) return { statusCode: 400, headers, body: JSON.stringify({error:'imageBase64 required'}) };
    const id = process.env.MODAL_PROXY_TOKEN_ID;
    const secret = process.env.MODAL_PROXY_TOKEN_SECRET;
    if (!id || !secret) return { statusCode: 500, headers, body: JSON.stringify({error:'Modal credentials are not configured'}) };
    const endpoint = process.env.MODAL_ENDPOINT || 'https://jewelmatch2027--ep-jewelmatch-vision-server.us-west.modal.direct/v1/chat/completions';
    const model = process.env.MODAL_MODEL || 'minimax/minimax-m4';
    const prompt = `Inspect this outfit image. Identify garment colour, pattern, neckline, style and likely occasion. Return exactly 10 jewellery/accessory recommendations as valid JSON with key recommendations. Each item must have category (one of Necklace, Earrings, Maang tikka, Bangles, Bracelet, Ring, Nose pin, Hathphool, Kamarbandh, Beauty match), name and description. Do not add markdown.`;
    const response = await fetch(endpoint, {
      method:'POST',
      headers:{'Authorization':`Bearer ${id}.${secret}`,'Content-Type':'application/json'},
      body:JSON.stringify({model,stream:false,messages:[
        {role:'user',content:[
          {type:'text',text:prompt},
          {type:'image_url',image_url:{url:`data:${mimeType};base64,${imageBase64}`}}
        ]}
      ]})
    });
    const raw = await response.text();
    if (!response.ok) return {statusCode:502,headers,body:JSON.stringify({error:'Modal request failed',upstreamStatus:response.status,details:raw.slice(0,1200)})};
    const payload=JSON.parse(raw);
    const content=payload.choices?.[0]?.message?.content;
    const text=typeof content==='string'?content:JSON.stringify(content);
    const cleaned=text.replace(/^```json\s*/i,'').replace(/```\s*$/,'').trim();
    const parsed=JSON.parse(cleaned);
    return {statusCode:200,headers,body:JSON.stringify(parsed)};
  } catch (e) {
    return {statusCode:500,headers,body:JSON.stringify({error:'Analysis failed',details:String(e)})};
  }
};
