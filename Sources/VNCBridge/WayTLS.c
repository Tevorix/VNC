//
// Tevorix VNC
// Copyright (c) 2026 Tevorix Labs
// SPDX-License-Identifier: GPL-2.0-or-later
//
// See LICENSE for licensing details.
//

#include "WayTLS.h"
#include <openssl/ssl.h>
#include <openssl/err.h>
#include <netdb.h>
#include <arpa/inet.h>
#include <unistd.h>
#include <sys/time.h>
#include <poll.h>
#include <pthread.h>
#include <fcntl.h>
#include <string.h>
#include <stdio.h>
#include <stdlib.h>
#include <errno.h>

#include <openssl/core_names.h>
#include <openssl/param_build.h>
#include <openssl/rand.h>
#include <openssl/rsa.h>
#include <gcrypt.h>

typedef unsigned char Byte;
typedef struct { Byte key[32],counter[16]; } Direction;
typedef struct {
    int net,local,method;
    SSL *tls;
    Direction tx,rx;
    Byte record[65536];
    size_t begin,end;
} Link;
static int io(int,SSL*,void*,size_t,int);
static pthread_once_t once=PTHREAD_ONCE_INIT;
static int ready;
static void initialize_crypto(void){ready=gcry_check_version("1.9.0")!=NULL;}
static void format_pin(char out[96],const Byte digest[32]){
    for(int i=0;i<32;i++)snprintf(out+i*3,96-i*3,i==31?"%02X":"%02X:",digest[i]);
}
static int ka_size(Link *l){return l->method==129||l->method==133?32:16;}
static int eax_record(Link *l,Byte *data,size_t n,int sending){
    if(n>65535)return 0;
    Direction *dir=sending?&l->tx:&l->rx;
    Byte header[2]={(Byte)(n>>8),(Byte)n},tag[16];
    gcry_cipher_hd_t h=NULL;
    int k=ka_size(l),ok=0;
    if(gcry_cipher_open(&h,k==32?GCRY_CIPHER_AES256:GCRY_CIPHER_AES128,GCRY_CIPHER_MODE_EAX,0))return 0;
    if(gcry_cipher_setkey(h,dir->key,k)||gcry_cipher_setiv(h,dir->counter,16)||
       gcry_cipher_authenticate(h,header,2))goto done;
    if(sending){
        if((n&&gcry_cipher_encrypt(h,data,n,NULL,0))||gcry_cipher_gettag(h,tag,16)||
           !io(l->net,NULL,header,2,1)||!io(l->net,NULL,data,n,1)||!io(l->net,NULL,tag,16,1))goto done;
    }else{
        if(!io(l->net,NULL,data,n,0)||!io(l->net,NULL,tag,16,0)||
           (n&&gcry_cipher_decrypt(h,data,n,NULL,0))||gcry_cipher_checktag(h,tag,16))goto done;
    }
    for(int i=0;i<16;i++)if(++dir->counter[i]){ok=1;break;}
done:
    gcry_cipher_close(h);return ok;
}
static int fill_record(Link *l){
    for(int i=0;i<16;i++){
        uint16_t len;
        if(!io(l->net,NULL,&len,2,0))return 0;
        size_t n=ntohs(len);
        if(!eax_record(l,l->record,n,0))return 0;
        if(n){l->begin=0;l->end=n;return 1;}
    }
    return 0;
}
static int ra_read(Link *l,Byte *out,size_t n){
    while(n){
        if(l->begin==l->end&&!fill_record(l))return 0;
        size_t part=l->end-l->begin;if(part>n)part=n;
        memcpy(out,l->record+l->begin,part);out+=part;n-=part;l->begin+=part;
    }
    return 1;
}
static int pending(Link *l){return l->tls?SSL_pending(l->tls):l->end>l->begin;}
static int receive_data(Link *l,Byte *buf,int cap){
    if(l->tls)return SSL_read(l->tls,buf,cap);
    if(l->method==2)return (int)recv(l->net,buf,cap,0);
    if(!pending(l)&&!fill_record(l))return -1;
    int n=(int)(l->end-l->begin);if(n>cap)n=cap;
    memcpy(buf,l->record+l->begin,n);l->begin+=n;return n;
}
static int send_data(Link *l,Byte *buf,int n){
    if(l->tls||l->method==2)return io(l->net,l->tls,buf,n,1);
    return eax_record(l,buf,n,1);
}
static int hash_pair(Link *l,const Byte *a,size_t an,const Byte *b,size_t bn,Byte *out){
    EVP_MD_CTX *ctx=EVP_MD_CTX_new();
    int ok=ctx&&EVP_DigestInit_ex(ctx,ka_size(l)==32?EVP_sha256():EVP_sha1(),NULL)
        &&EVP_DigestUpdate(ctx,a,an)&&EVP_DigestUpdate(ctx,b,bn)&&EVP_DigestFinal_ex(ctx,out,NULL);
    EVP_MD_CTX_free(ctx);return ok;
}
static int derive(Link *l,const Byte *server,const Byte *client){
    int n=ka_size(l);
    memset(&l->tx,0,sizeof l->tx);memset(&l->rx,0,sizeof l->rx);
    return hash_pair(l,server,n,client,n,l->tx.key)&&hash_pair(l,client,n,server,n,l->rx.key);
}
static EVP_PKEY *parse_key(const Byte *key,int n){
    BIGNUM *m=BN_bin2bn(key,n,NULL),*e=BN_bin2bn(key+n,n,NULL);
    OSSL_PARAM_BLD *builder=OSSL_PARAM_BLD_new(); OSSL_PARAM *params=NULL;
    EVP_PKEY_CTX *ctx=EVP_PKEY_CTX_new_from_name(NULL,"RSA",NULL);
    EVP_PKEY *pub=NULL;
    if(m&&e&&BN_is_odd(m)&&BN_is_odd(e)&&BN_num_bits(e)>=2&&BN_num_bits(e)<=64&&
       builder&&ctx&&OSSL_PARAM_BLD_push_BN(builder,OSSL_PKEY_PARAM_RSA_N,m)&&
       OSSL_PARAM_BLD_push_BN(builder,OSSL_PKEY_PARAM_RSA_E,e)&&
       (params=OSSL_PARAM_BLD_to_param(builder))&&EVP_PKEY_fromdata_init(ctx)>0&&
       EVP_PKEY_fromdata(ctx,&pub,EVP_PKEY_PUBLIC_KEY,params)>0){
        EVP_PKEY_CTX *check=EVP_PKEY_CTX_new(pub,NULL);
        if(!check||EVP_PKEY_public_check(check)!=1){EVP_PKEY_free(pub);pub=NULL;}
        EVP_PKEY_CTX_free(check);
    }
    EVP_PKEY_CTX_free(ctx);OSSL_PARAM_free(params);OSSL_PARAM_BLD_free(builder);BN_free(m);BN_free(e);
    return pub;
}
static int export_component(EVP_PKEY *key,const char *which,Byte *out,int n){
    BIGNUM *v=NULL;
    int ok=EVP_PKEY_get_bn_param(key,which,&v)&&BN_bn2binpad(v,out,n)==n;
    BN_free(v);return ok;
}
static int rsa_exchange(EVP_PKEY *key,int encrypt,const Byte *in,size_t n,Byte *out,size_t *outlen){
    EVP_PKEY_CTX *ctx=EVP_PKEY_CTX_new(key,NULL);
    int ok=ctx&&(encrypt?EVP_PKEY_encrypt_init(ctx):EVP_PKEY_decrypt_init(ctx))>0
       &&EVP_PKEY_CTX_set_rsa_padding(ctx,RSA_PKCS1_PADDING)>0
       &&(encrypt?EVP_PKEY_encrypt(ctx,out,outlen,in,n):EVP_PKEY_decrypt(ctx,out,outlen,in,n))>0;
    EVP_PKEY_CTX_free(ctx);return ok;
}
#define CHECK(condition,reason) do{if(!(condition)){snprintf(error,256,"%s",reason);goto cleanup;}}while(0)
static int rsa_login(Link *l,const char *user,const char *pass,const char *pin,char *fp,char *error){
    int fd=l->net,k=ka_size(l),hashlen=k==32?32:20,ok=0;
    EVP_PKEY *server=NULL,*client=NULL;
    Byte srv[2052],cli[516],enc[1024],srandom[256],crandom[32],digest[32],expect[32],login[512],sub;
    uint32_t bits,code;uint16_t size;unsigned int len=0;
    CHECK(io(fd,NULL,srv,4,0),"Missing RSA key size.");
    memcpy(&bits,srv,4);bits=ntohl(bits);
    CHECK(bits>=2048&&bits<=8192,"Server RSA key must be 2048–8192 bits. Check the configured server key.");
    int n=(int)((bits+7)/8);
    CHECK(io(fd,NULL,srv+4,n*2,0),"Incomplete server RSA key.");
    server=parse_key(srv+4,n);
    CHECK(server&&EVP_PKEY_get_bits(server)==(int)bits,"Invalid server RSA key.");
    X509_PUBKEY *spki=NULL;
    CHECK(X509_PUBKEY_set(&spki,server),"Cannot encode server key.");
    int hashed=ASN1_item_digest(ASN1_ITEM_rptr(X509_PUBKEY),EVP_sha256(),spki,digest,&len);
    X509_PUBKEY_free(spki);
    CHECK(hashed&&len==32,"Cannot fingerprint server key.");
    format_pin(fp,digest);
    CHECK(pin&&*pin,"RSA-SPKI");
    CHECK(strcmp(pin,fp)==0,"Server RSA key changed. Verify the new identity before creating a new profile.");
    client=EVP_PKEY_Q_keygen(NULL,NULL,"RSA",(size_t)2048);
    bits=htonl(2048);memcpy(cli,&bits,4);
    CHECK(client&&export_component(client,OSSL_PKEY_PARAM_RSA_N,cli+4,256)&&
          export_component(client,OSSL_PKEY_PARAM_RSA_E,cli+260,256)&&io(fd,NULL,cli,sizeof cli,1),"RSA client key exchange failed.");
    size_t outlen=sizeof enc;
    CHECK(RAND_bytes(crandom,k)==1&&rsa_exchange(server,1,crandom,k,enc,&outlen)&&outlen==(size_t)n,"RSA exchange failed.");
    size=htons((uint16_t)n);
    CHECK(io(fd,NULL,&size,2,1)&&io(fd,NULL,enc,n,1)&&io(fd,NULL,&size,2,0)&&ntohs(size)==256&&io(fd,NULL,enc,256,0),"RSA exchange interrupted.");
    outlen=sizeof srandom;
    CHECK(rsa_exchange(client,0,enc,256,srandom,&outlen)&&outlen==(size_t)k&&derive(l,srandom,crandom),"RSA session setup failed.");
    CHECK(hash_pair(l,cli,sizeof cli,srv,4+2*n,digest)&&hash_pair(l,srv,4+2*n,cli,sizeof cli,expect)&&
          eax_record(l,digest,hashlen,1)&&ra_read(l,digest,hashlen)&&CRYPTO_memcmp(expect,digest,hashlen)==0,"RSA server authentication failed.");
    CHECK(ra_read(l,&sub,1)&&(sub==1||sub==2),"Unsupported RSA credential request.");
    size_t u=sub==1?strlen(user):0,p=strlen(pass);
    CHECK(u<=255&&p<=255,"RSA login supports up to 255 UTF-8 bytes per field.");
    CHECK(sub!=1||u,"Enter the device username in Edit connection.");
    login[0]=(Byte)u;memcpy(login+1,user,u);login[u+1]=(Byte)p;memcpy(login+u+2,pass,p);
    CHECK(eax_record(l,login,u+p+2,1),"Encrypted login interrupted.");
    if(l->method==13||l->method==133){
        Byte next[32];
        CHECK(RAND_bytes(crandom,k)==1,"Random number generation failed.");
        memcpy(next,crandom,k);
        CHECK(eax_record(l,next,k,1)&&ra_read(l,srandom,k)&&l->begin==l->end&&derive(l,srandom,crandom),"RSA-AES second exchange failed.");
    }
    CHECK(ra_read(l,(Byte*)&code,4),"Missing encrypted login result.");
    CHECK(code==0,"Server rejected the login.");
    ok=1;
cleanup:
    EVP_PKEY_free(server);EVP_PKEY_free(client);
    OPENSSL_cleanse(login,sizeof login);OPENSSL_cleanse(srandom,sizeof srandom);OPENSSL_cleanse(crandom,sizeof crandom);
    return ok;
}
static int legacy_login(Link *l,const char *pass,char *error){
    Byte key[8]={0},block[16];uint32_t code;gcry_cipher_hd_t h=NULL;int ok=0;
    for(int i=0;i<8&&pass[i];i++){
        for(int j=0;j<8;j++)key[i]|=((unsigned char)pass[i]>>j&1)<<(7-j);
    }
    CHECK(io(l->net,NULL,block,16,0)&&!gcry_cipher_open(&h,GCRY_CIPHER_DES,GCRY_CIPHER_MODE_ECB,0)&&
          !gcry_cipher_setkey(h,key,8)&&!gcry_cipher_encrypt(h,block,16,NULL,0)&&
          io(l->net,NULL,block,16,1)&&io(l->net,NULL,&code,4,0),"VNC password authentication failed.");
    CHECK(code==0,"Server rejected the VNC password.");ok=1;
cleanup:
    if(h)gcry_cipher_close(h);
    OPENSSL_cleanse(key,sizeof key);return ok;
}

static void tune(int fd) {
    struct timeval timeout={12,0};
    setsockopt(fd,SOL_SOCKET,SO_RCVTIMEO,&timeout,sizeof timeout);
    setsockopt(fd,SOL_SOCKET,SO_SNDTIMEO,&timeout,sizeof timeout);
#ifdef SO_NOSIGPIPE
    int one=1; setsockopt(fd,SOL_SOCKET,SO_NOSIGPIPE,&one,sizeof one);
#endif
}
static int dial(const char *host,int port) {
    struct addrinfo hint={0},*list=NULL;
    hint.ai_socktype=SOCK_STREAM;
    char service[16]; snprintf(service,sizeof service,"%d",port);
    if(getaddrinfo(host,service,&hint,&list)) return -1;
    int fd=-1;
    for(struct addrinfo *ai=list;ai;ai=ai->ai_next){
        fd=socket(ai->ai_family,SOCK_STREAM,0);
        if(fd<0)continue;
        int flags=fcntl(fd,F_GETFL);
        fcntl(fd,F_SETFL,flags|O_NONBLOCK);
        int ok=connect(fd,ai->ai_addr,ai->ai_addrlen)==0;
        if(!ok && errno==EINPROGRESS){
            struct pollfd p={fd,POLLOUT,0}; int status=0; socklen_t n=sizeof status;
            ok=poll(&p,1,8000)>0 && !getsockopt(fd,SOL_SOCKET,SO_ERROR,&status,&n) && !status;
        }
        if(ok){fcntl(fd,F_SETFL,flags);tune(fd);break;}
        close(fd);fd=-1;
    }
    freeaddrinfo(list);return fd;
}
static int io(int fd,SSL *ssl,void *data,size_t n,int writing) {
    unsigned char *b=data;
    while(n){
        int r;
        if(ssl) r=writing?SSL_write(ssl,b,(int)n):SSL_read(ssl,b,(int)n);
        else r=writing?(int)send(fd,b,n,0):(int)recv(fd,b,n,0);
        if(r<=0)return 0;
        b+=r;n-=r;
    }
    return 1;
}
static void dispose(Link *l){
    if(l->local>=0)close(l->local);
    if(l->tls && SSL_is_init_finished(l->tls)) (void)SSL_shutdown(l->tls);
    SSL_free(l->tls);if(l->net>=0)close(l->net);OPENSSL_cleanse(l,sizeof *l);free(l);
}
static void *pump(void *arg){
    Link *l=arg; int fd=l->local;
    unsigned char b[16384];
    // Only this private socketpair sees a synthetic RFB greeting. The remote
    // server has already authenticated us and expects ClientInit next.
    unsigned char greeting[]="RFB 003.008\n", offer[]={1,1}, success[4]={0};
    if(!io(fd,NULL,greeting,12,1)||!io(fd,NULL,b,12,0)||memcmp(greeting,b,12)||
       !io(fd,NULL,offer,2,1)||!io(fd,NULL,b,1,0)||b[0]!=1||
       !io(fd,NULL,success,4,1))goto done;
    for(;;){
        struct pollfd p[2]={{fd,POLLIN,0},{l->net,POLLIN,0}};
        int r=poll(p,2,pending(l)?0:-1);
        if(r<0){if(errno==EINTR)continue;break;}
        if(p[0].revents){
            int n=(int)recv(fd,b,sizeof b,0);
            if(n<=0||!send_data(l,b,n))break;
        }
        if(p[1].revents||pending(l)){
            int n=receive_data(l,b,sizeof b);
            if(n<=0||!io(fd,NULL,b,n,1))break;
        }
    }
done:
    dispose(l);return NULL;
}
#define REQUIRE(test,msg) do{if(!(test)){snprintf(error,256,"%s",msg);goto fail;}}while(0)
int way_open(const char *host,int port,const char *user,const char *pass,
             const char *pin,char fingerprint[96],char error[256]){
    fingerprint[0]=error[0]=0;
    Link *l=calloc(1,sizeof *l);
    if(!l){snprintf(error,256,"Out of memory");return -1;}
    l->local=-1;l->net=dial(host,port);
    int fd=l->net; SSL_CTX *ctx=NULL; X509 *cert=NULL;
    unsigned char b[1024],sel=19,version[]={0,2},digest[32];
    uint32_t subtype=htonl(262),result=0;
    unsigned int length=0;int pair[2];pthread_t worker;
    REQUIRE(fd>=0,"Cannot reach the VNC host. Check the address and port.");
    unsigned char reply[]="RFB 003.008\n";
    size_t got=0;
    while(got<12){
        ssize_t r=recv(fd,b+got,12-got,0);
        if(r<0 && errno==EINTR)continue;
        if(r<=0){
            const char *cause=r==0?"closed":(errno==EAGAIN||errno==EWOULDBLOCK)?"timed out":"failed";
            snprintf(error,256,"RFB greeting %s after %zu of 12 bytes.",cause,got);
            goto fail;
        }
        got+=(size_t)r;
    }
    REQUIRE(!memcmp(b,"RFB ",4)&&b[7]=='.'&&b[11]=='\n',"Invalid RFB greeting.");
    for(int i=4;i<11;i++){
        if(i!=7) REQUIRE(b[i]>='0'&&b[i]<='9',"Malformed RFB version.");
    }
    REQUIRE(memcmp(b+4,reply+4,7)>=0,"Server version is below RFB 3.8.");
    fprintf(stderr,"[Tevorix] Server %.11s, requesting RFB 003.008\n",(char *)b);
    REQUIRE(io(fd,NULL,reply,12,1),"Failed to send RFB 3.8 reply.");
    REQUIRE(io(fd,NULL,b,1,0),"Server did not reply to RFB 3.8 negotiation.");
    REQUIRE(b[0],"Server refused the RFB 3.8 connection.");
    int count=b[0];
    REQUIRE(io(fd,NULL,b,count,0),"Incomplete RFB security type list.");
    char offered[1024]={0};
    size_t pos=0;
    for(int i=0;i<count;i++)
        pos+=(size_t)snprintf(offered+pos,sizeof offered-pos,"%s%u",i?",":"",(unsigned)b[i]);
    fprintf(stderr,"[Tevorix] Offered security types: %s\n",offered);
    // No automatic retry after a login, verification or negotiation error.
    static const Byte order[]={19,129,133,5,13,2};
    sel=0;
    for(size_t i=0;i<sizeof order;i++)if(memchr(b,order[i],count)){sel=order[i];break;}
    if(!sel){snprintf(error,256,"Unsupported VNC security types: %.190s",offered);goto fail;}
    if(sel==2){
        REQUIRE(!pin||!*pin||!strcmp(pin,"ALLOW-LEGACY-ONCE"),"A pinned server offered only unencrypted VNC. Login blocked.");
        REQUIRE(pin&&!strcmp(pin,"ALLOW-LEGACY-ONCE"),"LEGACY-VNC");
    }else if(pin&&!strcmp(pin,"ALLOW-LEGACY-ONCE")){
        snprintf(error,256,"Server security changed during confirmation. Reconnect.");goto fail;
    }
    l->method=sel;
    fprintf(stderr,"[Tevorix] Selected security type: %u\n",(unsigned)sel);
    REQUIRE(io(fd,NULL,&sel,1,1),"Could not select security type.");
    if(sel!=19){
        pthread_once(&once,initialize_crypto);
        REQUIRE(ready,"libgcrypt 1.9 or later required.");
        if(sel==2){if(!legacy_login(l,pass,error))goto fail;}
        else if(!rsa_login(l,user,pass,pin,fingerprint,error))goto fail;
        goto authenticated;
    }
    REQUIRE(io(fd,NULL,b,2,0)&&!memcmp(b,version,2)&&io(fd,NULL,version,2,1)&&io(fd,NULL,b,1,0)&&b[0]==0,"VeNCrypt 0.2 negotiation failed.");
    REQUIRE(io(fd,NULL,b,1,0)&&b[0],"No VeNCrypt subtypes.");
    count=b[0];int found=0;
    REQUIRE(io(fd,NULL,b,count*4,0),"Incomplete subtype list.");
    for(int i=0;i<count;i++)if(!memcmp(b+i*4,&subtype,4))found=1;
    if(!found){
        fprintf(stderr,"[Tevorix] VeNCrypt subtypes:");
        for(int i=0;i<count;i++){
            uint32_t v; memcpy(&v,b+i*4,4); fprintf(stderr," %u",(unsigned)ntohl(v));
        }
        fprintf(stderr,"\n");
    }
    REQUIRE(found&&io(fd,NULL,&subtype,4,1)&&io(fd,NULL,b,1,0)&&b[0]==1,"Server did not accept X509Plain (262).");
    ctx=SSL_CTX_new(TLS_client_method());
    REQUIRE(ctx&&SSL_CTX_set_min_proto_version(ctx,TLS1_2_VERSION),"Cannot initialize TLS.");
    // A verified out-of-band leaf pin is the trust anchor. No application
    // credentials are sent during discovery, or before checking this TLS peer.
    l->tls=SSL_new(ctx);SSL_CTX_free(ctx);ctx=NULL;
    REQUIRE(l->tls&&SSL_set_fd(l->tls,fd)&&SSL_connect(l->tls)==1,"TLS handshake failed.");
    cert=SSL_get1_peer_certificate(l->tls);
    REQUIRE(cert&&X509_digest(cert,EVP_sha256(),digest,&length)&&length==32,"No usable server certificate.");
#if OPENSSL_VERSION_MAJOR >= 4
    REQUIRE(X509_check_certificate_times(NULL,cert,NULL)==1,"Certificate expired or not yet valid. Check clocks and certificate dates.");
#else
    REQUIRE(X509_cmp_current_time(X509_get0_notBefore(cert))<0&&X509_cmp_current_time(X509_get0_notAfter(cert))>0,"Certificate expired or not yet valid. Check clocks and certificate dates.");
#endif
    X509_free(cert);cert=NULL;
    for(int i=0;i<32;i++)snprintf(fingerprint+i*3,96-i*3,i==31?"%02X":"%02X:",digest[i]);
    REQUIRE(pin&&*pin,"Verify the certificate before signing in.");
    REQUIRE(!strcmp(pin,fingerprint),"Server certificate changed. Login blocked. Verify the Pi before resetting trust.");
    size_t u=strlen(user),p=strlen(pass);
    REQUIRE(u<=4096&&p<=4096,"Username or password too long.");
    uint32_t sizes[2]={htonl((uint32_t)u),htonl((uint32_t)p)};
    REQUIRE(io(fd,l->tls,sizes,8,1)&&io(fd,l->tls,(void*)user,u,1)&&io(fd,l->tls,(void*)pass,p,1)&&io(fd,l->tls,&result,4,0),"Server closed during sign-in.");
    REQUIRE(result==0,"Server rejected the username or password.");
authenticated:
    REQUIRE(!socketpair(AF_UNIX,SOCK_STREAM,0,pair),"Cannot create private viewer connection.");
    l->local=pair[1];tune(pair[0]);tune(pair[1]);
    if(pthread_create(&worker,NULL,pump,l)){close(pair[0]);snprintf(error,256,"Cannot start TLS worker.");goto fail;}
    pthread_detach(worker);return pair[0];
fail:
    X509_free(cert);SSL_CTX_free(ctx);dispose(l);return -1;
}
