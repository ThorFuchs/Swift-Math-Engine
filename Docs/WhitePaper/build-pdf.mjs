// Reproducible, dependency-free Markdown reading edition renderer.
// Usage: node build-pdf.mjs (from any working directory).
import { readFileSync, writeFileSync } from 'node:fs';
function buildPDF(markdown) {
  const W=595,H=842,M=47,CW=W-2*M;
  const ink="#172b42",teal="#177b70",muted="#526778",line="#c6d1d8",blue="#3866ab";
  const pages=[],refs=[],figures=[],sectionPages=[];
  let page=null,y=0,section="";
  const num=n=>Number(n.toFixed(2)).toString();
  const rgb=h=>[1,3,5].map(i=>num(parseInt(h.slice(i,i+2),16)/255)).join(" ");
  const normalize=s=>s.replace(/[‘’]/g,"'").replace(/[“”]/g,'"').replace(/[–—]/g,"-").replace(/·/g," / ").replace(/→/g,"->").replace(/≥/g,">=").replace(/≤/g,"<=").replace(/[^\x20-\x7e]/g,"?");
  const esc=s=>normalize(s).replace(/([\\()])/g,"\\$1");
  const measure=(s,size,font="F1")=>[...normalize(s)].reduce((a,c)=>a+(font==="F4"?.60:/[ilI.,'!:;|]/.test(c)?.26:/[mwMW@%]/.test(c)?.85:/[A-Z0-9]/.test(c)?.65:c===" "?.29:.54),0)*size;
  const wrap=(s,w,size,font="F1")=>{
    const out=[];let cur="";
    for(let word of normalize(s).split(/\s+/)){
      if(!word)continue;
      if(measure(word,size,font)>w){
        if(cur){out.push(cur);cur="";}
        let chunk="";
        for(const ch of word){if(chunk&&measure(chunk+ch,size,font)>w){out.push(chunk);chunk="";}chunk+=ch;}
        cur=chunk;continue;
      }
      if(cur&&measure(cur+" "+word,size,font)>w){out.push(cur);cur=word;}
      else cur+=(cur?" ":"")+word;
    }
    if(cur)out.push(cur);return out.length?out:[""];
  };
  const cmd=s=>page.ops.push(s);
  const textAt=(s,x,t,size=10.5,font="F1",color=ink)=>{
    cmd(`BT /${font} ${num(size)} Tf ${rgb(color)} rg 1 0 0 1 ${num(x)} ${num(H-t)} Tm (${esc(s)}) Tj ET`);
  };
  const rect=(x,t,w,h,fill,stroke=null,lw=.7)=>{
    cmd(`${fill?rgb(fill)+" rg ":""}${stroke?rgb(stroke)+" RG "+num(lw)+" w ":""}${num(x)} ${num(H-t-h)} ${num(w)} ${num(h)} re ${fill&&stroke?"B":fill?"f":"S"}`);
  };
  const poly=(pts,color=line,width=.8,dashed=false)=>{
    cmd(`${rgb(color)} RG ${num(width)} w ${dashed?"[4 3] 0 d":"[] 0 d"} ${pts.map((p,i)=>`${num(p[0])} ${num(H-p[1])} ${i?"l":"m"}`).join(" ")} S [] 0 d`);
  };
  const arrow=(pts,dashed=false)=>{
    poly(pts,"#7b909f",.8,dashed);
    let end=pts.at(-1),prev=pts.at(-2),dx=end[0]-prev[0],dy=end[1]-prev[1],l=Math.hypot(dx,dy)||1;
    dx/=l;dy/=l;let a=[end[0]-5*dx+2.5*dy,end[1]-5*dy-2.5*dx],b=[end[0]-5*dx-2.5*dy,end[1]-5*dy+2.5*dx];
    cmd(`${rgb("#7b909f")} rg ${num(end[0])} ${num(H-end[1])} m ${num(a[0])} ${num(H-a[1])} l ${num(b[0])} ${num(H-b[1])} l h f`);
  };
  function newPage(cover=false){
    page={ops:[],links:[],cover};pages.push(page);
    if(!cover){
      rect(M,37,5,9,teal);textAt("SWIFT MATH ENGINE  /  ARCHITECTURE WHITE PAPER",M+12,45,8.1,"F2",muted);
      textAt("DRAFT 0.1",W-M-47,45,8,"F2",teal);poly([[M,55],[W-M,55]],line,.7);
      y=73;
    }else y=M;
  }
  function ensure(h){if(y+h>H-57)newPage();}
  function refURL(url){
    const absolute=url.startsWith("../SM00/")?"https://github.com/ThorFuchs/Swift-Math-Engine/blob/63d72d270358534c6af69150c4f600c5670172d6/Docs/SM00/"+url.slice(8):url;
    let i=refs.findIndex(v=>v===absolute);if(i<0){refs.push(absolute);i=refs.length-1;}return i+1;
  }
  function plain(s){return s.replace(/\[([^\]]+)\]\(([^)]+)\)/g,(_,label,url)=>label+" ["+refURL(url)+"]").replace(/\*\*/g,"").replace(/(?<!\w)\*([^*]+)\*/g,"$1").replace(/`/g,"");}
  function paragraph(s,opts={}){
    const size=opts.size||10.6,font=opts.font||"F1",color=opts.color||ink,leading=opts.leading||15.1,x=opts.x||M,w=opts.w||CW;
    const ls=wrap(plain(s),w,size,font);
    ensure(Math.min(ls.length,3)*leading+3);
    ls.forEach((l,i)=>{if(y+leading>H-57)newPage();textAt(l,x,y+size,size,font,color);y+=leading;});
    y+=opts.after??8;
  }
  function heading(s){
    let ls=wrap(s,CW-12,18,"F2"),h=ls.length*22+19;
    ensure(h+58);y+=6;rect(M,y+1,4,18,teal);
    ls.forEach(l=>{textAt(l,M+12,y+16,18,"F2",ink);y+=22;});
    y+=8;section=s;sectionPages.push({title:s,page:pages.length});
  }
  function table(rows){
    const n=rows[0].length;
    let widths=n===4?[104,137,176,84]:n===3?[99,112,290]:[139,362];
    if(n===4&&rows[0][0].includes("Output family"))widths=[117,144,75,165];
    if(n===3&&rows[0][0]==="Version")widths=[58,100,343];
    const vals=rows.map(row=>row.map(plain));
    function rowHeight(row,head){return Math.max(...row.map((c,i)=>wrap(c,widths[i]-14,head?9:9.2,head?"F2":"F1").length))*12.4+14;}
    function draw(row,head,idx){
      const h=rowHeight(row,head);rect(M,y,CW,h,head?"#e3ebf0":idx%2?"#f5f8fa":"#ffffff");
      let x=M;
      row.forEach((c,i)=>{wrap(c,widths[i]-14,head?9:9.2,head?"F2":"F1").forEach((v,j)=>textAt(v,x+7,y+12+j*12.4,head?9:9.2,head?"F2":"F1",head?ink:muted));x+=widths[i];});
      poly([[M,y+h],[M+CW,y+h]],line,.45);y+=h;
    }
    ensure(rowHeight(vals[0],true)+rowHeight(vals[1]||vals[0],false));draw(vals[0],true,0);
    for(let i=1;i<vals.length;i++){if(y+rowHeight(vals[i],false)>H-57){newPage();draw(vals[0],true,0);}draw(vals[i],false,i);}
    y+=13;
  }
  const configurations=[
    [["A"],["B"],["C"],["D","E"],["F","G"],["H"]],
    [["T","N"],["F"],["KF","I","OF"],["M","X","K","O"],["L"],["Q","U","S"]],
    [["A"],["B"],["C"],["D","E"],["G","H","F"]],
    [["I"],["R","S"],["K","O"],["L"]],
    [["A"],["B"],["C","G"],["D","E","F"]],
    [["A"],["B","C"],["D","E"],["F","H","G"]],
    [["A","E"],["B","F"],["C","G"],["D","H"],["I"]],
    [["A","B","C"],["D","E","F"]]
  ];
  const themes={inherited:["#eef2f6","#64748b"],changed:["#e7effb","#3866ab"],extended:["#e4f3ef","#177b70"]};
  function diagram(raw,caption){
    const idx=figures.length,labels={},classes={},edges=[];
    raw.forEach(l=>{
      for(const m of l.matchAll(/([A-Z][A-Z0-9]*)\["([^"]+)"\]/g))labels[m[1]]=m[2];
      let e=l.match(/^\s*([A-Z][A-Z0-9]*)(?:\["[^"]+"\])?\s*(-->|-\.\->)\s*([A-Z][A-Z0-9]*)/);if(e)edges.push([e[1],e[3],e[2]!=="-->"]);
      let c=l.match(/^\s*class\s+([\w,]+)\s+(\w+);/);if(c)c[1].split(",").forEach(k=>classes[k]=c[2]);
    });
    const rows=configurations[idx];if(!rows||Object.keys(labels).length!==rows.flat().length||rows.flat().some(k=>!labels[k]))throw Error("Diagram node mismatch "+(idx+1));
    const rowStep=53,nodeH=35,topPad=24,bottomPad=20,hh=topPad+rows.length*rowStep-18+bottomPad;
    const cap=wrap(plain(caption),CW,8.8,"F3");
    ensure(hh+cap.length*12+19);let top=y;
    rect(M,top,CW,hh,"#fafcfd",line,.6);
    textAt("FIGURE "+String(idx+1).padStart(2,"0"),M+12,top+15,8,"F2",teal);
    const positions={};
    rows.forEach((row,i)=>{
      const available=CW-32,slot=available/row.length;
      row.forEach((k,j)=>{const w=Math.min(row.length===1?232:slot-13,slot-12),x=M+16+slot*(j+.5)-w/2;positions[k]={x,t:top+topPad+i*rowStep,w,h:nodeH,row:i};});
    });
    const nodeList=Object.entries(positions);
    function intersects(p,q,r){
      const left=r.x-3,right=r.x+r.w+3,upper=r.t-3,lower=r.t+r.h+3;
      if(p[0]===q[0])return p[0]>left&&p[0]<right&&Math.max(p[1],q[1])>upper&&Math.min(p[1],q[1])<lower;
      if(p[1]===q[1])return p[1]>upper&&p[1]<lower&&Math.max(p[0],q[0])>left&&Math.min(p[0],q[0])<right;
      return false;
    }
    edges.forEach(([a,b,d])=>{
      const A=positions[a],B=positions[b];if(!A||!B)throw Error("Unknown diagram edge");
      let p,q,pts;
      if(A.row===B.row){
        const right=A.x<B.x;p=[right?A.x+A.w:A.x,A.t+A.h/2];q=[right?B.x:B.x+B.w,B.t+B.h/2];
        pts=[p,q];
      }else{
        const down=A.row<B.row;const out=edges.filter(e=>e[0]===a),inn=edges.filter(e=>e[1]===b);
        const sx=A.x+A.w*(out.length===1?.5:(out.findIndex(e=>e[1]===b)+1)/(out.length+1)),tx=B.x+B.w*(inn.length===1?.5:(inn.findIndex(e=>e[0]===a)+1)/(inn.length+1));
        p=[sx,down?A.t+A.h:A.t];q=[tx,down?B.t:B.t+B.h];
        const py=p[1]+(down?7:-7),qy=q[1]+(down?-7:7);
        const candidates=[(p[0]+q[0])/2,p[0],q[0],M+7,W-M-7,...Array.from({length:23},(_,i)=>M+10+i*(CW-20)/22)];
        let best=null;
        for(const lane of candidates){
          let candidate=[p,[p[0],py],[lane,py],[lane,qy],[q[0],qy],q].filter((v,i,ar)=>!i||v[0]!==ar[i-1][0]||v[1]!==ar[i-1][1]);
          let hit=0;for(let i=1;i<candidate.length;i++)for(const [k,r] of nodeList)if(k!==a&&k!==b&&intersects(candidate[i-1],candidate[i],r))hit++;
          let cost=hit*10000+candidate.slice(1).reduce((v,c,i)=>v+Math.abs(c[0]-candidate[i][0])+Math.abs(c[1]-candidate[i][1]),0);
          if(!best||cost<best.cost)best={cost,pts:candidate};
        }
        pts=best.pts;
      }
      arrow(pts,d);
    });
    nodeList.forEach(([k,p])=>{
      const [fill,stroke]=themes[classes[k]]||themes.inherited;rect(p.x,p.t,p.w,p.h,fill,stroke,.8);
      const ls=wrap(labels[k],p.w-13,9,"F2");if(ls.length>3)throw Error("Diagram label too large");
      const base=p.t+(p.h-(ls.length-1)*10.4)/2+3;
      ls.forEach((s,i)=>textAt(s,p.x+(p.w-measure(s,9,"F2"))/2,base+i*10.4,9,"F2",ink));
    });
    y+=hh+7;cap.forEach(l=>{textAt(l,M,y+8.8,8.8,"F3",muted);y+=12;});y+=10;
    figures.push({number:idx+1,page:pages.length,nodes:Object.keys(labels).length,edges:edges.length});
  }
  newPage(true);
  rect(0,0,W,9,teal);textAt("ENGINE ARCHITECTURE",M,85,11,"F2",teal);
  textAt("Swift Math",M,151,47,"F2",ink);textAt("Engine",M,205,47,"F2",ink);
  poly([[M,232],[W-M,232]],line,1);
  textAt("From KaTeX to a native mathematical",M,270,19,"F1",muted);
  textAt("publishing architecture",M,296,19,"F1",muted);
  textAt("ARCHITECTURE WHITE PAPER",M,345,10,"F2",teal);
  textAt("Working draft 0.1  /  29 November 2026",M,367,12,"F1",ink);
  const cards=[["01","Compile","Validated notation and provenance"],["02","Typeset","Independent typography and layout"],["03","Export","Structural and geometric outputs"]];
  cards.forEach((c,i)=>{
    const t=408+i*66;rect(M,t,CW,54,i===1?"#e7effb":"#e4f3ef");textAt(c[0],M+13,t+22,10,"F2",teal);
    textAt(c[1],M+44,t+20,13,"F2",ink);textAt(c[2],M+44,t+38,10,"F1",muted);
  });
  textAt("Compile once. Lay out once per resolved profile. Export many.",M,638,11.5,"F2",ink);
  y=669;paragraph("Design narrative, not a frozen specification or a compatibility certificate. The accepted SM00 architecture record remains authoritative.",{size:10.3,color:muted,w:CW,after:0});
  textAt("github.com/ThorFuchs/Swift-Math-Engine",M,779,10,"F1",teal);
  newPage();
  const input=markdown.split(/\r?\n/);let i=0;
  while(i<input.length){
    let l=input[i].trim();
    if(!l){i++;continue;}
    if(i===0||l==="## From KaTeX to a native mathematical publishing architecture"||l.startsWith("**Architecture white paper")){i++;continue;}
    if(l.startsWith("~~~mermaid")){
      let raw=[];while(++i<input.length&&!input[i].startsWith("~~~"))raw.push(input[i]);
      i++;while(i<input.length&&!input[i].trim())i++;
      const caption=input[i]&&input[i].trim().startsWith("*Figure")?input[i++].trim():"";
      diagram(raw,caption);continue;
    }
    if(l.startsWith("~~~")){
      let block=[];while(++i<input.length&&!input[i].startsWith("~~~"))block.push(input[i]);i++;
      const lines=block.flatMap(v=>wrap(v,CW-24,9,"F4"));ensure(lines.length*12+20);rect(M,y,CW,lines.length*12+16,"#eef2f6",line,.5);
      lines.forEach((v,j)=>textAt(v,M+12,y+13+j*12,9,"F4",ink));y+=lines.length*12+25;continue;
    }
    if(l.startsWith("## ")){heading(l.slice(3));i++;continue;}
    if(l.startsWith("|")){
      let rows=[];while(i<input.length&&input[i].trim().startsWith("|")){
        const row=input[i++].trim().slice(1,-1).split("|").map(v=>v.trim());if(!row.every(v=>/^:?-+:?$/.test(v)))rows.push(row);
      }table(rows);continue;
    }
    if(l.startsWith("- ")){paragraph("- "+l.slice(2),{x:M+11,w:CW-11,after:4});i++;continue;}
    if(l.startsWith("**The central principle")){ensure(43);rect(M,y,CW,36,"#e4f3ef");const s=plain(l);wrap(s,CW-22,11,"F2").forEach((v,j)=>textAt(v,M+11,y+14+j*13,11,"F2",ink));y+=45;i++;continue;}
    let par=[l];i++;while(i<input.length&&input[i].trim()&&!/^(## |~~~|\||- )/.test(input[i].trim()))par.push(input[i++].trim());
    paragraph(par.join(" "));
  }
  heading("Reference links");
  refs.forEach((url,j)=>{
    const ls=wrap("["+String(j+1)+"] "+url,CW,8.5,"F1");ensure(ls.length*12+5);
    const top=y;ls.forEach(v=>{textAt(v,M,y+8.5,8.5,"F1",blue);y+=12;});
    page.links.push({x:M,t:top,w:CW,h:ls.length*12,url});y+=4;
  });
  if(figures.length!==8)throw Error("Expected eight figures");
  const encode=selected=>{
    const objs=[];const reserve=()=>{objs.push("");return objs.length;};const set=(n,v)=>objs[n-1]=v;
    const root=reserve(),tree=reserve(),f1=reserve(),f2=reserve(),f3=reserve(),f4=reserve(),info=reserve();
    [["Helvetica",f1],["Helvetica-Bold",f2],["Helvetica-Oblique",f3],["Courier",f4]].forEach(([f,id])=>set(id,`<< /Type /Font /Subtype /Type1 /BaseFont /${f} /Encoding /WinAnsiEncoding >>`));
    const ids=[];
    selected.forEach((p,j)=>{
      const idx=pages.indexOf(p)+1,ops=p.ops.slice();
      if(!p.cover){ops.push(`${rgb(line)} RG 0.6 w ${M} 43 m ${W-M} 43 l S`);ops.push(`BT /F1 8 Tf ${rgb(muted)} rg 1 0 0 1 ${M} 29 Tm (Working draft 0.1 - architecture not frozen) Tj ET`);ops.push(`BT /F2 8 Tf ${rgb(teal)} rg 1 0 0 1 ${W-M-40} 29 Tm (${idx} / ${pages.length}) Tj ET`);}
      const stream=ops.join("\n")+"\n",c=reserve(),pid=reserve();set(c,`<< /Length ${stream.length} >>\nstream\n${stream}endstream`);
      const ann=p.links.map(l=>{const id=reserve();set(id,`<< /Type /Annot /Subtype /Link /Rect [${num(l.x)} ${num(H-l.t-l.h)} ${num(l.x+l.w)} ${num(H-l.t)}] /Border [0 0 0] /A << /S /URI /URI (${esc(l.url)}) >> >>`);return id;});
      set(pid,`<< /Type /Page /Parent ${tree} 0 R /MediaBox [0 0 ${W} ${H}] /Resources << /Font << /F1 ${f1} 0 R /F2 ${f2} 0 R /F3 ${f3} 0 R /F4 ${f4} 0 R >> >> /Contents ${c} 0 R${ann.length?" /Annots ["+ann.map(a=>a+" 0 R").join(" ")+"]":""} >>`);ids.push(pid);
    });
    set(root,`<< /Type /Catalog /Pages ${tree} 0 R >>`);set(tree,`<< /Type /Pages /Count ${ids.length} /Kids [${ids.map(a=>a+" 0 R").join(" ")}] >>`);
    set(info,"<< /Title (Swift Math Engine - Architecture White Paper) /Subject (Working draft 0.1 - 29 November 2026) /Creator (Markdown architecture paper renderer) >>");
    let pdf="%PDF-1.4\n";const offsets=[0];objs.forEach((v,i)=>{if(!v)throw Error("Missing PDF object");offsets.push(pdf.length);pdf+=`${i+1} 0 obj\n${v}\nendobj\n`;});
    const xref=pdf.length;pdf+=`xref\n0 ${objs.length+1}\n0000000000 65535 f \n${offsets.slice(1).map(o=>String(o).padStart(10,"0")+" 00000 n \n").join("")}trailer\n<< /Size ${objs.length+1} /Root ${root} 0 R /Info ${info} 0 R >>\nstartxref\n${xref}\n%%EOF\n`;
    if(/[^\x00-\x7f]/.test(pdf))throw Error("Non-ASCII PDF");return pdf;
  };
  return {pdf:encode(pages),report:{pages:pages.length,figures,sections:sectionPages,links:refs.length},proof:()=>encode([pages[0],pages[figures[1].page-1]])};
}
const source = readFileSync(new URL('./Architecture.md', import.meta.url), 'utf8');
const result = buildPDF(source);
writeFileSync(new URL('./Architecture.pdf', import.meta.url), result.pdf, 'ascii');
console.log(JSON.stringify(result.report, null, 2));
