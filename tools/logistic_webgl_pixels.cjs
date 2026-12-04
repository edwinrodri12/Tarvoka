'use strict';
function need(ok,message){if(!ok)throw Error(message);}
function normalized(rect,strict=false){
  return Array.isArray(rect)&&rect.length===4&&rect.every(n=>Number.isFinite(n)&&(strict?n>0&&n<1:n>=0&&n<=1))&&rect[0]<rect[2]&&rect[1]<rect[3];
}
function pixels(image,canvas,holder,pack,menu=null){
  need(image&&Number.isInteger(image.width)&&Number.isInteger(image.height)&&image.width>0&&image.height>0&&image.data?.length===4*image.width*image.height,'Invalid screenshot');
  need(canvas&&['x','y','width','height'].every(k=>Number.isFinite(canvas[k]))&&canvas.width>0&&canvas.height>0,'Missing canvas rectangle');
  need(normalized(holder)&&normalized(pack,true),'Invalid projected rectangles');
  const [x0,y0,x1,y1]=holder,[u0,v0,u1,v1]=pack;
  // Ignore machine-roundoff at exact integer pixel boundaries.
  const x=Math.ceil(canvas.x+canvas.width*(x0+(x1-x0)*u0)-1e-7);
  const y=Math.ceil(canvas.y+canvas.height*(y0+(y1-y0)*v0)-1e-7);
  const right=Math.floor(canvas.x+canvas.width*(x0+(x1-x0)*u1)+1e-7);
  const bottom=Math.floor(canvas.y+canvas.height*(y0+(y1-y0)*v1)+1e-7);
  need(x>=0&&y>=0&&right<=image.width&&bottom<=image.height&&right-x>=16&&bottom-y>=16,'Pack pixels outside screenshot');
  if(menu){
    need(['x','y','width','height'].every(k=>Number.isFinite(menu[k]))&&menu.width>=0&&menu.height>=0,'Invalid menu rectangle');
    need(!(x<menu.x+menu.width&&right>menu.x&&y<menu.y+menu.height&&bottom>menu.y),'Navigation obscures pack pixels');
  }
  let count=0,foreground=0,colors=new Set();
  for(let row=y;row<bottom;row++)for(let col=x;col<right;col++){
    const i=4*(row*image.width+col),r=image.data[i],g=image.data[i+1],b=image.data[i+2];
    need(image.data[i+3]===255,'Transparent screenshot pixel');
    count++;
    if(Math.abs(r-20)+Math.abs(g-35)+Math.abs(b-45)>25){
      foreground++;
      colors.add((r>>4)*256+(g>>4)*16+(b>>4));
    }
  }
  need(foreground/count>0.15&&colors.size>=6,'Pack render blank or uniform');
  return {rect:[x,y,right,bottom],foreground_ratio:foreground/count,color_bins:colors.size};
}
function receipt(r,manifest){
  need(r&&manifest&&r.role==='infantry_logistic'&&r.revision==='V94.5'&&r.revision===manifest.logistic_preview_revision&&r.review_only===true&&r.native_viewport===true&&r.physical_pack===true&&r.faction_paint_valid===true&&r.pack_parts===3&&r.pack_triangles===240&&r.lod===13&&Number.isInteger(r.visible_meshes)&&r.visible_meshes>50&&Array.isArray(r.transparent_meshes)&&r.transparent_meshes.length===0,'Wrong real logistic model');
  need(Number.isFinite(r.rear_alignment)&&r.rear_alignment>0.65&&r.rear_alignment<=1.00001&&Number.isSafeInteger(r.viewport_width)&&r.viewport_width>0&&Number.isSafeInteger(r.viewport_height)&&r.viewport_height>0,'Invalid native rear view');
  need(normalized(r.holder_normalized)&&normalized(r.pack_rect,true),'Invalid native framing');
  const f=r.framing;
  need(f&&f.focus==='general'&&['width_ratio','height_ratio','center_x_ratio','center_y_ratio'].every(k=>Number.isFinite(f[k]))&&f.width_ratio>0&&f.width_ratio<=0.83&&f.height_ratio>=0.65&&f.height_ratio<=0.79&&Math.abs(f.center_x_ratio)<0.02&&Math.abs(f.center_y_ratio)<0.02,'Full-body framing too small, clipped or off-center');
  return true;
}
function manifestMatches(actual,expected){
  for(const k of ['source_commit','bundle_sha256','logistic_kit_sha256'])need(typeof expected[k]==='string'&&new RegExp('^[a-f0-9]{'+(k==='source_commit'?40:64)+'}$').test(expected[k])&&actual[k]===expected[k],'Stale or invalid manifest '+k);
  need(actual.logistic_preview_revision==='V94.5'&&expected.logistic_preview_revision===actual.logistic_preview_revision&&actual.logistic_entry==='?unidad=logistico'&&expected.logistic_entry===actual.logistic_entry,'Wrong logistic manifest contract');
  return true;
}
module.exports={pixels,receipt,manifestMatches};
