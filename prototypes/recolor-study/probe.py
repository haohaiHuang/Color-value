"""Run once explicitly to send the four demo PNGs to the chosen installed CLI.
Run in an isolated temporary directory. Only keep final JSON and usage, never tool logs."""
from pathlib import Path
from PIL import Image, ImageCms
import io,json,sys,subprocess,time,tempfile,re
root=Path(__file__).resolve().parent
targets=['播放圆钮的圆形底色，不含三角','已播放的进度条连同圆点','歌名文字，不含歌手',
         '待确认文字及前面圆点','重新同步按钮底色，不含文字','产品照片四字',
         '星期二的柱子','星期五的柱子','增长百分比文字连同箭头',
         '底部示例中的主按钮底色，不含白字','上方主色色块底色，不含白字','底部示例中警告二字的文字，不含底色']
ids=[c+str(i) for c in 'ABCD' for i in range(1,4)]
prompt="""只根据所附四张 PNG 按顺序 A B C D 做界面视觉定位，不调用任何工具，不读文件，不进行其他操作。每张三个需要单独换色的目标。请用图像左上角为原点的千分比坐标（横纵各独立为0到1000），紧贴目标可见外缘给矩形box=[左,上,右,下]，point=[横,纵]须落在目标实色内部，尽量避开镂空、底色以外的字、文字周围的空隙。hex 是该目标原本的估计颜色 #RRGGBB。role 用简短中文说明它在界面上的用途，protect 指出一处不能跟着变色的具体邻近或同色对象。只输出 JSON，结构 {"items":[{"id":"A1","box":[0,0,0,0],"point":[0,0],"hex":"#000000","role":"…","protect":"…"}]}，按下列顺序给全12项。\n"""+'\n'.join(a+' '+b for a,b in zip(ids,targets))
def prepare(folder):
    for k in 'ABCD':
        im=Image.open(root/'fixtures'/(k+'.png')).convert('RGBA')
        if 'icc_profile' in im.info:
            src=ImageCms.ImageCmsProfile(io.BytesIO(im.info['icc_profile']))
            im=ImageCms.profileToProfile(im,src,ImageCms.createProfile('sRGB'))
        out=Image.new('RGB',im.size,'white')
        out.paste(im,mask=im.getchannel('A'))
        out.save(folder/(k+'.png'))
blind_prompt="""只看附带的一张产品界面截图，不使用任何工具，用户想把它变成可交互换色的模板。请自行找出最多10个值得独立改色的界面对象，同色不同用途要能单独选，图片素材不要改。每项 role 为面向普通人的简短具体中文名称，hex 是原色，box 是紧贴该对象的 [左,上,右,下]，point 选在该对象的实色内部。坐标原点左上角，横纵均为0到1000千分比。只返回 JSON，如 {"items":[{"role":"名称","hex":"#000000","box":[0,0,0,0],"point":[0,0]}],"protect":"应保护的素材"}。"""
def run(name,folder,blind=False):
    request=blind_prompt if blind else prompt
    files=['A.png'] if blind else [k+'.png' for k in 'ABCD']
    if name=='pi':
        cmd=['pi','--mode','json','--no-session','--offline','--no-tools','--no-mcp','--no-context-files','--no-skills','--no-prompt-templates','--no-extensions','--no-approve','--thinking','low','--system-prompt','Analyze only the attached screenshots. Output JSON only.','-p',*['@'+f for f in files],request]
    elif name=='codex':
        cmd=['codex','exec','--json','--ignore-user-config','--skip-git-repo-check','--ephemeral','-s','read-only','-c','model_reasoning_effort="low"','-i',','.join(files),'--',request]
    else: raise ValueError(name)
    start=time.monotonic()
    p=subprocess.run(cmd,cwd=folder,stdin=subprocess.DEVNULL,capture_output=True,text=True,timeout=180)
    elapsed=round(time.monotonic()-start,2)
    output='';usage={};model=None;failures=[];tool=False
    for line in p.stdout.splitlines():
        try: e=json.loads(line)
        except ValueError:continue
        kind=e.get('type')
        if kind=='message_end' and e['message']['role']=='assistant':
            m=e['message'];model=m.get('model');usage=m.get('usage',{})
            output=''.join(x['text'] for x in m['content'] if x.get('type')=='text')
            if m.get('errorMessage'):failures.append(m['errorMessage'][:220])
        if kind=='item.completed':
            item=e['item']
            if item.get('type')=='agent_message':output=item['text']
            if item.get('type') in ['command_execution','mcp_tool_call','file_change']:tool=True
        if kind=='turn.completed':usage=e.get('usage',{})
        if kind=='error':failures.append(str(e.get('message'))[:140])
    print(name,p.returncode,elapsed,model,usage, 'tools:',tool)
    if not output:
        print('No final answer:',failures[-1:] or p.stderr[-240:]);sys.exit(1)
    if tool:raise ValueError('tool use detected')
    result=json.loads(re.sub(r'^```(?:json)?\s*|\s*```$','',output.strip()))
    if blind:return dict(seconds=elapsed,model=model,usage=usage,items=result['items'],protect=result.get('protect'))
    assert [d['id'] for d in result['items']]==ids
    return dict(seconds=elapsed,model=model,usage=usage,items=result['items'])
if __name__=='__main__':
    with tempfile.TemporaryDirectory() as path:
        folder=Path(path);prepare(folder)
        result=run(sys.argv[1],folder,'--blind' in sys.argv)
        Path(sys.argv[2]).write_text(json.dumps(result,ensure_ascii=False,indent=2))
