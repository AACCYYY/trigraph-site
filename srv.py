import http.server,time,sys,os
os.chdir('site')
class H(http.server.SimpleHTTPRequestHandler):
    def log_message(s,*a):pass
    def do_GET(s):
        if s.path.startswith('/beat?'):
            open('../beats.txt','a').write('%.1f %s\n'%(time.time(),s.path[6:80]));s.send_response(204);s.end_headers();return
        super().do_GET()
http.server.ThreadingHTTPServer(('',8080),H).serve_forever()
