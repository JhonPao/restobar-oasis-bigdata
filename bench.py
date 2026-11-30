import sys, time, os, json, shutil, statistics as st, platform
import numpy as np, pandas as pd, psutil
SEED=42; REPS=5
scales={'S1':10_000,'S2':100_000,'S3':1_000_000}
p=int(sys.argv[1]); which=sys.argv[2].split(',')
base='data'; os.makedirs(base,exist_ok=True)
def gen(n):
    rng=np.random.default_rng(SEED)
    ped=pd.DataFrame({'PedidoId':np.arange(1,n+1),
        'Fecha':pd.Timestamp('2023-12-01')+pd.to_timedelta(rng.integers(0,36*30,n),unit='D'),
        'MetodoPago':rng.choice(['EFECTIVO','TARJETA','YAPE','PLIN','TRANSFERENCIA'],n,p=[.35,.30,.20,.10,.05]),
        'Servicio':rng.choice(['MESA','LLEVAR','DOMICILIO'],n,p=[.7,.2,.1])})
    k=rng.integers(1,6,n); pid=np.repeat(ped.PedidoId.values,k)
    m=len(pid)
    det=pd.DataFrame({'PedidoId':pid,'ProductoId':rng.integers(1,61,m),'Cantidad':rng.integers(1,5,m),
        'PrecioUnitario':np.round(rng.uniform(4,60,m),2)})
    # defectos leves reales del generador (para ETL): 0.5% duplicados de detalle
    dup=det.sample(frac=0.005,random_state=SEED); det=pd.concat([det,dup],ignore_index=True)
    prod=pd.DataFrame({'ProductoId':np.arange(1,61),'CategoriaId':np.arange(1,61)%8+1})
    return ped,det,prod
def q_pandas(ped,det,prod):
    d=det.drop_duplicates().merge(ped,on='PedidoId'); d['Total']=d.Cantidad*d.PrecioUnitario; d['ym']=d.Fecha.dt.to_period('M')
    r={}
    r['Q1']=d.groupby('ym').agg(v=('Total','sum'),n=('PedidoId','nunique'))
    r['Q2']=(r['Q1'].v/r['Q1'].n)
    r['Q3']=d.groupby('ProductoId').Cantidad.sum().nlargest(10)
    r['Q4']=d.merge(prod,on='ProductoId').groupby(['CategoriaId','ym']).Total.sum()
    x=d.groupby('MetodoPago').Total.sum(); r['Q5']=x/x.sum()*100
    return r
from pyspark.sql import SparkSession, functions as F, Window
spark=SparkSession.builder.master(f'local[{p}]').appName('b').config('spark.sql.shuffle.partitions',str(2*p)).config('spark.driver.memory','3g').config('spark.ui.enabled','false').getOrCreate()
spark.sparkContext.setLogLevel('ERROR')
rows=[]
def timeit(f):
    t=time.perf_counter(); r=f(); return time.perf_counter()-t,r
for sc in which:
    n=scales[sc]; d=f'{base}/{sc}'
    if not os.path.exists(d+'/ped.parquet'):
        os.makedirs(d,exist_ok=True); ped,det,prod=gen(n)
        ped.to_parquet(d+'/ped.parquet'); det.to_parquet(d+'/det.parquet'); prod.to_parquet(d+'/prod.parquet')
    nrows=len(pd.read_parquet(d+'/det.parquet'))
    # ETL Spark: bronze -> silver (limpieza, join, total, partición año/mes)
    def etl():
        ped=spark.read.parquet(d+'/ped.parquet'); det=spark.read.parquet(d+'/det.parquet').dropDuplicates().filter('Cantidad>0 and PrecioUnitario>=0')
        s=det.join(ped,'PedidoId').withColumn('Total',F.col('Cantidad')*F.col('PrecioUnitario')).withColumn('anio',F.year('Fecha')).withColumn('mes',F.month('Fecha'))
        out=f'{d}/silver_p{p}'; shutil.rmtree(out,ignore_errors=True)
        s.write.mode('overwrite').partitionBy('anio','mes').parquet(out); return out
    etl_t=[];
    for i in range(REPS+1):
        t,out=timeit(etl); 
        if i>0: etl_t.append(t)
    rows.append(dict(solucion='Spark',p=p,escala=sc,consulta='ETL',filas=nrows,mediana=st.median(etl_t),media=st.mean(etl_t),desv=st.pstdev(etl_t),throughput=nrows/st.median(etl_t)))
    silver=spark.read.parquet(out); prod=spark.read.parquet(d+'/prod.parquet')
    qs={'Q1':lambda:silver.groupBy('anio','mes').agg(F.sum('Total').alias('v'),F.countDistinct('PedidoId').alias('n')).collect(),
        'Q2':lambda:silver.groupBy('anio','mes').agg((F.sum('Total')/F.countDistinct('PedidoId')).alias('t')).collect(),
        'Q3':lambda:silver.groupBy('ProductoId').agg(F.sum('Cantidad').alias('u')).orderBy(F.desc('u')).limit(10).collect(),
        'Q4':lambda:silver.join(F.broadcast(prod),'ProductoId').groupBy('CategoriaId','anio','mes').agg(F.sum('Total')).collect(),
        'Q5':lambda:silver.groupBy('MetodoPago').agg(F.sum('Total').alias('v')).withColumn('pct',F.col('v')/F.sum('v').over(Window.partitionBy())*100).collect()}
    for q,f in qs.items():
        ts=[]
        for i in range(REPS+1):
            t,_=timeit(f)
            if i>0: ts.append(t)
        rows.append(dict(solucion='Spark',p=p,escala=sc,consulta=q,filas=nrows,mediana=st.median(ts),media=st.mean(ts),desv=st.pstdev(ts)))
    if p==2:  # línea base tradicional de un solo hilo (pandas) sobre los mismos datos
        ped=pd.read_parquet(d+'/ped.parquet'); det=pd.read_parquet(d+'/det.parquet'); prd=pd.read_parquet(d+'/prod.parquet')
        ts=[]
        for i in range(REPS+1):
            t,_=timeit(lambda:q_pandas(ped,det,prd))
            if i>0: ts.append(t)
        rows.append(dict(solucion='pandas',p=1,escala=sc,consulta='Q1-Q5',filas=nrows,mediana=st.median(ts),media=st.mean(ts),desv=st.pstdev(ts)))
    print(sc,'ok',flush=True)
pd.DataFrame(rows).to_csv(f'res_p{p}.csv',index=False)
