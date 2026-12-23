///|
let screen_unlock : String =
  #|# Only the crop enters Vision. Keep matching and the SSH check in the holder.
  #|vision = r"""
  #|ObjC.import('Vision')
  #|const data = $.NSFileHandle.fileHandleWithStandardInput.readDataToEndOfFile
  #|const r = $.VNRecognizeTextRequest.alloc.init
  #|r.recognitionLanguages = ['zh-Hans','en-US']
  #|r.usesLanguageCorrection = false
  #|r.recognitionLevel = 0
  #|const handler = $.VNImageRequestHandler.alloc.initWithDataOptions(data,$.NSDictionary.dictionary)
  #|if (!handler.performRequestsError($.NSArray.arrayWithObject(r),Ref())) throw Error()
  #|const rows = []
  #|for (let i=0; i<r.results.count; i++) {
  #|    const o = r.results.objectAtIndex(i), b = o.boundingBox
  #|    const c = o.topCandidates(1).objectAtIndex(0)
  #|    rows.push([ObjC.unwrap(c.string),c.confidence,Math.round(b.origin.x*940),
  #|        Math.round((1-b.origin.y-b.size.height)*600),Math.round(b.size.width*940),Math.round(b.size.height*600)])
  #|}
  #|JSON.stringify(rows)
  #|"""
  #|
  #|def lock_prompt(image,account):
  #|    data = subprocess.check_output(['/usr/bin/osascript','-l','JavaScript','-e',vision],
  #|             input=image,env=clean,stderr=subprocess.DEVNULL,timeout=6)
  #|    name,field,hint = sorted(json.loads(data),key=lambda r:r[3])
  #|    for text,score,x,y,w,h in (name,field,hint):
  #|        require(0.5<=score<=1 and 0<x<x+w<940 and 0<y<y+h<600)
  #|    require(name[0]==account and name[1]>=0.95 and field[0]=='输入密码' and field[1]>=0.95
  #|            and hint[0].replace(' ','')=='使用触控ID或输入密码')
  #|    _,_,x,y,w,h = field
  #|    # Locate the left edge inside the centered field, relative to its type.
  #|    require(21<=h<=35 and 3.1*h<=w<=4.7*h and 4*h<=470-x<=6*h and 405<=y<=440
  #|            and 1.8*h<=y-name[3]<=3.4*h and 1.6*h<=hint[3]-y<=3*h
  #|            and 7*h<=hint[4]<=11*h and name[4]<=14*h)
  #|    for _,_,left,_,width,height in (name,hint):
  #|        require(abs(left+width/2-470)<h and 0.8*h<=height<=1.7*h)
  #|    return [x,y,w,h]
  #|
  #|def unlock_screen(client,peer,ssh,entry,live,account,until):
  #|    def permit(message):
  #|        check_stream(peer)
  #|        require(client.poll() is None and not select.select([client.stdout],[],[],0)[0])
  #|        left = until-time.monotonic()
  #|        require(left>0)
  #|        client.stdin.write(json.dumps([message,int((time.time()+left)*1000)]).encode()+b'\n')
  #|    permit('inspect')
  #|    header = client.stdout.readline(64)
  #|    require(re.fullmatch(rb'frame [1-9][0-9]{0,6}\n',header))
  #|    length = int(header.split()[1])
  #|    require(length<=1500000)
  #|    image = bytearray()
  #|    while len(image)<length:
  #|        chunk = client.stdout.read(length-len(image))
  #|        require(chunk)
  #|        image.extend(chunk)
  #|    permit(lock_prompt(image,account))
  #|    client_event(client,peer,b'ready')
  #|    started = time.monotonic()
  #|    same_lock(observe_peer(ssh,entry,live),live)
  #|    require(time.monotonic()-started<3)
  #|    until = min(until,time.monotonic()+0.75)
  #|    permit('submit')
  #|    client_event(client,peer,b'submitted')
